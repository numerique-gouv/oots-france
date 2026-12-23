# Untransformed: chapter 1 §4.2 leaves any « format transformation » to the
# portal.
#
# The body carries the evidence and nothing else, so the two identifiers that
# say which exchange it answers travel in the query string. They are the pair
# chapter 4.4 §4.3.2 defines — an `ExchangeId`, which OOTS introduces « to
# correlate all messages belonging to a single Evidence Request-Response
# exchange », and a `ConversationId`, whose messages « MUST relate to that
# user » — and carrying them on this hop is what chapter 1 §7.9 asks of a
# national link, which « must include all data elements required for enabling
# logging for end-to-end correlation, tracking and tracing of data flows ».
class EvidenceForwarder
  TIMEOUT = 10

  # The gateway erased the message as it handed it over. A delivery whose answer
  # was lost may arrive twice, under the same signature, and the contract asks
  # the receiver to accept each one.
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

  MIDDLEWARE = lambda { |builder|
    # Outside the retry, so that the retry sees the status itself.
    builder.response :raise_error
    # Outside the retry too: a redirection is final.
    builder.use RefuseRedirection
    builder.request :retry, RETRY
  }

  def initialize(signature: DeliverySignature.new)
    @signature = signature
  end

  def deliver(evidence, requester, exchange)
    PublicHost.new.connect(requester.delivery_url, refusal: 'clients.evidence_forwarder.internal_host', timeout: TIMEOUT,
      verify: requester.public_hosts_only, middleware: MIDDLEWARE, unresolved: resolving_again(exchange)) do |connection|
      post(connection, evidence, requester, exchange)
    end
  rescue Faraday::ClientError, Faraday::ServerError => e
    raise unless e.response_status

    raise_refusal(e, requester)
  end

  private

  attr_reader :signature

  def post(connection, evidence, requester, exchange)
    headers = { 'Content-Type' => evidence.mime_type, DeliverySignature::HEADER => signature.call(evidence.content, exchange) }

    connection.post(requester.delivery_url, evidence.content, headers) do |request|
      request.params.update(exchange: exchange.exchange_id, conversation: exchange.conversation_id)
    end
  end

  # Said by the host and the status alone: Faraday writes the whole address into
  # the message of a status, and the path or query the service provider declared
  # may carry a secret the log must not receive — nor the cause, which keeps
  # Faraday's message.
  def raise_refusal(error, requester)
    status = error.response_status
    raise error.class.new(
      I18n.t('clients.evidence_forwarder.refused', host: URI.parse(requester.delivery_url).hostname, status:), { status: }
    ), cause: nil
  end

  def resolving_again(exchange)
    lambda { |error, retries|
      next false if retries == RETRY[:max]

      Rails.logger.warn(LogLine.t('clients.evidence_forwarder.retrying',
        exchange_id: exchange.exchange_id, attempt: retries + 2, cause: error.message))
      Kernel.sleep(RETRY[:interval] * (RETRY[:backoff_factor]**retries))
      true
    }
  end
end
