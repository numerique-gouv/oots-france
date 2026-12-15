# Hands the evidence back to the French service provider that asked for it.
#
# Sent as what it is — the bytes of the part, under the type the response
# declared for it, which is the format the exchange requested — and not wrapped
# in a JSON envelope: the receiver saves the body to a file, and anything else
# makes it unpack a serialised byte array first. Untransformed: chapter 1 §4.2
# leaves any « format transformation » to the portal.
#
# The body carries the evidence and nothing else, so the two identifiers that
# say which exchange it answers travel in the query string. They are the pair
# chapter 4.4 §4.3.2 defines — an `ExchangeId`, which OOTS introduces « to
# correlate all messages belonging to a single Evidence Request-Response
# exchange », and a `ConversationId`, whose messages « MUST relate to that
# user » — and carrying them on this hop is what chapter 1 §7.9 asks of a
# national link, which « must include all data elements required for enabling
# logging for end-to-end correlation, tracking and tracing of data flows ». A
# service provider leading two users at once can place a delivery only if it
# receives them: without any, it holds bytes and no question they answer. They
# are named the way `GET /api/v1/evidence_requests/:exchange_id` names them (`exchange`,
# `conversation`), so that a caller reads one vocabulary from this deployment
# and not two.
#
# What proves the sender is the `Oots-Signature` header `DeliverySignature`
# writes: the same two identifiers, the digest of the body and the service
# provider's own reference, signed with a key this deployment publishes.
#
# The delivery address of a registration is called, where this deployment runs
# over TLS, only if its host is public, and at an address verified
# (`PublicHost`): the connection is built per address for that, and a retry
# reuses its pinned address rather than resolving the name again. A name that
# does not resolve is tried again as a connection that got no answer would be;
# an internal host is final.
class EvidenceForwarder
  TIMEOUT = 10

  # The gateway erased the message as it handed it over, so a delivery that
  # fails for good leaves the evidence held for withdrawal. A passing failure is
  # worth retrying, to spare the provider that detour: what got no HTTP answer,
  # and a gateway in front of the service provider that could not reach it, are
  # tried again.
  # A delivery whose answer was lost may thus arrive twice, under the same
  # signature, and the contract asks the receiver to accept each one.
  RETRY = {
    max: 2, interval: 0.5, backoff_factor: 2, methods: %i[post], retry_statuses: [502, 503, 504],
    exceptions: Faraday::Retry::Middleware::DEFAULT_EXCEPTIONS + [Faraday::ConnectionFailed],
    # Followed, `Retry-After` would hold the worker past the delivery
    # reservation; capped by `max_interval`, it would stop the retry instead.
    header_parser_block: ->(_value) {},
    # The exchange from the query string and never the whole address, which is
    # the service provider's own and may carry whatever it put there. A retried
    # status raises a `Faraday::RetriableResponse` whose message is empty.
    retry_block: lambda { |env:, retry_count:, exception:, **|
      Rails.logger.warn(LogLine.t('clients.evidence_forwarder.retrying',
        exchange_id: Faraday::Utils.parse_query(env.url.query).to_h['exchange'],
        attempt: retry_count + 2, cause: exception.try(:response_status) || exception.message))
    },
  }.freeze

  def self.connection(address = nil)
    Faraday.new(request: { open_timeout: TIMEOUT, timeout: TIMEOUT }) do |builder|
      # Outside the retry, so that the retry sees the status itself.
      builder.response :raise_error
      # Outside the retry too: a redirection is final.
      builder.use RefuseRedirection
      builder.request :retry, RETRY
      builder.adapter(:net_http) { |http| http.ipaddr = address }
    end
  end

  def initialize(connection: nil, signature: DeliverySignature.new)
    @connection = connection
    @signature = signature
  end

  def deliver(evidence, requester, exchange)
    addresses = requester.public_hosts_only ? verified_addresses(requester, exchange) : [nil]

    PublicHost.first_answering(addresses) { |address| post(address, evidence, requester, exchange) }
  rescue Faraday::ClientError, Faraday::ServerError => e
    raise unless e.response_status

    raise_refusal(e, requester)
  end

  private

  attr_reader :signature

  def post(address, evidence, requester, exchange)
    headers = { 'Content-Type' => evidence.mime_type, DeliverySignature::HEADER => signature.call(evidence.content, exchange) }

    connection(address).post(requester.delivery_url, evidence.content, headers) do |request|
      request.params.update(exchange: exchange.exchange_id, conversation: exchange.conversation_id)
    end
  end

  # Said by the host and the status alone: Faraday writes the whole address into
  # the message of a status, and the path or query the service provider declared
  # may carry a secret the log must not receive — nor the cause, which keeps
  # Faraday's message. Under the same class, which the log line names.
  def raise_refusal(error, requester)
    status = error.response_status
    raise error.class.new(
      I18n.t('clients.evidence_forwarder.refused', host: URI.parse(requester.delivery_url).hostname, status:), { status: }
    ), cause: nil
  end

  def connection(address) = @connection || self.class.connection(address)

  def verified_addresses(requester, exchange, retries: 0)
    PublicHost.new.verified_addresses(requester.delivery_url, refusal: 'clients.evidence_forwarder.internal_host')
  rescue Faraday::ConnectionFailed => e
    raise if retries == RETRY[:max]

    wait_before_resolving(exchange, retries, e)
    verified_addresses(requester, exchange, retries: retries + 1)
  end

  def wait_before_resolving(exchange, retries, error)
    Rails.logger.warn(LogLine.t('clients.evidence_forwarder.retrying',
      exchange_id: exchange.exchange_id, attempt: retries + 2, cause: error.message))
    Kernel.sleep(RETRY[:interval] * (RETRY[:backoff_factor]**retries))
  end
end
