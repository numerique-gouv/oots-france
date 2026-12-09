# Talks to the Domibus WS plugin.
#
# No SOAP client: a `POST` in `text/xml` with basic authentication is all the
# plugin asks for. No MTOM and no WS-Security either — the gateway signs and
# encrypts the AS4 exchange itself, with its own keystore and truststore.
class DomibusClient
  WS_PLUGIN_PATH = 'services/wsplugin'.freeze

  # The Plugin User `scripts/configure_domibus.sh` creates on the gateway, the
  # same on every deployment: only its password is a secret.
  LOGIN = 'oots_ci'.freeze

  # What a request fails on before a byte of it has left — never an error an
  # established socket can also raise, such as `EHOSTUNREACH` after the request
  # was written. Only these let a `POST` be sent again: a `submitMessage` the
  # gateway took and answered too late would go out twice, and a
  # `retrieveMessage` it answered has erased its message —
  # `CollectPendingMessagesJob` asks again for whatever is left.
  NOT_SENT = [
    Errno::ECONNREFUSED, Errno::EADDRNOTAVAIL, Net::OpenTimeout, SocketError
  ].freeze

  # Bounds both the opening of the connection and the wait for the answer, in
  # seconds, on every call to the gateway, WS plugin and REST alike.
  TIMEOUT = 30

  RETRY = {
    max: 2, interval: 0.5, backoff_factor: 2,
    exceptions: Faraday::Retry::Middleware::DEFAULT_EXCEPTIONS + [Faraday::ConnectionFailed],
    retry_if: ->(_env, error) { not_sent?(error) },
    retry_block: lambda { |env:, retry_count:, exception:, **|
      Rails.logger.warn(LogLine.t('clients.domibus_client.retrying',
        operation: env.url.path, attempt: retry_count + 2, cause: exception.message))
    },
  }.freeze

  def self.not_sent?(error) = NOT_SENT.any? { error.try(:wrapped_exception).is_a?(it) }

  # Whether a submission that failed may still have been taken by the gateway:
  # the request left and no HTTP answer came back — a read timeout, a reset
  # connection —, or a `200` came back that the plugin's parser could not read.
  # An HTTP error or a SOAP fault, which carry their response, and a request
  # that never left, say for certain that it was not.
  def self.submission_outcome_unknown?(error)
    return true if error.is_a?(UnreadableMessageError)

    error.is_a?(Faraday::Error) && error.response.nil? && !not_sent?(error)
  end

  def initialize(connection: nil)
    @connection = connection
  end

  # A submission the gateway refuses is answered with a SOAP fault whose cause
  # Faraday's own message leaves out; a refusal without one is let through as it
  # came.
  def submit(envelope)
    SubmittedMessageParser.new(post_soap('submitMessage', envelope))
  rescue Faraday::Error => e
    reason = refusal_reason(SoapFaultParser.new(e.response&.dig(:body)))
    raise reason ? SubmissionRefused.new(reason, e.response) : e
  end

  def pending_messages(conversation_id: nil)
    request = ListPendingMessagesBuilder.new(conversation_id:).render

    PendingMessagesParser.new(post_soap('listPendingMessages', request))
  end

  # The PMode carries `retention_downloaded="0"`, so the gateway erases the
  # message as it answers: what comes back has to be dealt with there and then.
  def retrieve(message_id)
    request = RetrieveMessageBuilder.new(message_id:).render

    RetrievedMessageParser.new(post_soap('retrieveMessage', request))
  end

  # What the gateway recorded of its attempts to deliver a message France
  # submitted. A message it does not know is answered with a SOAP fault, which
  # reaches the caller as a `Faraday::Error`. `role` names the side France stood
  # on, for a message whose identifier the gateway may hold twice.
  def message_errors(message_id, role: nil)
    request = GetMessageErrorsBuilder.new(message_id:, access_point_role: role)

    MessageErrorsParser.new(post_soap(request.operation, request.render))
  end

  # The gateway pushes nothing about a test message, so its verdict is read
  # here.
  def message_status(message_id, role:)
    request = GetStatusBuilder.new(message_id:, access_point_role: role).render

    MessageStatusParser.new(post_soap('getStatusWithAccessPointRole', request))
  end

  # The plugin's credentials and policy, shared with `DomibusPartiesClient`,
  # which reads the same gateway through its REST interface.
  def self.connection
    Faraday.new(url: Settings.domibus_base_url, request: { open_timeout: TIMEOUT, timeout: TIMEOUT }) do |builder|
      builder.request :authorization, :basic, LOGIN, Settings.domibus_password
      builder.request :retry, RETRY
      builder.response :raise_error
      builder.adapter :net_http
    end
  end

  private

  # The code and the message of the fault, the code alone where it gives no
  # message, its words where it gives no code (`WebServiceImpl.generateFaultDetail`,
  # Domibus `5.2.2-JEE10`).
  def refusal_reason(fault)
    return fault.reason unless fault.code
    return fault.code unless fault.message

    I18n.t('clients.domibus_client.submission_refused', code: fault.code, message: fault.message)
  end

  def post_soap(operation, body)
    connection.post("#{WS_PLUGIN_PATH}/#{operation}", body, 'Content-Type' => 'text/xml').body
  end

  # Lazily, so the base URL is read now and not when the file loads, which
  # would freeze it for the life of the process.
  def connection = @connection ||= self.class.connection
end
