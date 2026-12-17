# The refusals of the requester contract, `/api/v1/evidence_requests`, and how each is
# rendered: a JSON carrying `code`, a stable name an integration programs
# against, and `error`, a sentence a person reads. One reason, one code; the
# same reason, the same code on every route.
#
# The statuses: neither the gateway nor the central directories are the
# caller's to fix, and a 422 would blame them for an outage upstream — while a
# configuration this deployment cannot build a message from is upstream of
# nobody, and would send the caller correcting a request that was never in
# question. Anything else in the request is theirs.
module RendersContractRefusals
  extend ActiveSupport::Concern

  REFUSALS = {
    service_closed: :not_implemented,
    unreadable_body: :bad_request,
    invalid_token: :unauthorized,
    requester_keys_unreachable: :bad_gateway,
    unknown_requester: :forbidden,
    procedure_not_registered: :forbidden,
    exemption_not_declared: :unprocessable_content,
    unknown_exchange: :not_found,
    evidence_erased: :gone,
    evidence_not_arrived: :not_found,
    evidence_not_held: :not_found,
    parameter_missing: :unprocessable_content,
    parameter_invalid: :unprocessable_content,
    unknown_procedure: :unprocessable_content,
    unknown_country: :unprocessable_content,
    unknown_requirement: :unprocessable_content,
    provider_classification_invalid: :unprocessable_content,
    common_services_refused: :bad_gateway,
    conversation_invalid: :unprocessable_content,
    specification_invalid: :unprocessable_content,
    format_invalid: :unprocessable_content,
    no_evidence_type: :unprocessable_content,
    unknown_evidence_type: :unprocessable_content,
    evidence_type_unchosen: :unprocessable_content,
    format_not_published: :unprocessable_content,
    no_provider: :unprocessable_content,
    # The directory waits on the user's answer to a question, which the caller
    # reads on the resolution: the state is upstream of the request, not a fault
    # in it.
    provider_classification_required: :bad_gateway,
    invalid_directory_entry: :bad_gateway,
    unsupported_specification: :bad_gateway,
    unannounced_specification: :unprocessable_content,
    gateway_refused: :bad_gateway,
    invalid_configuration: :internal_server_error,
    bad_request: :unprocessable_content,
    preview_not_awaited: :conflict,
    return_url_invalid: :unprocessable_content,
    provider_classifications_incomplete: :unprocessable_content,
    too_many_requests: :too_many_requests,
  }.freeze

  included do
    # First of all: every other refusal reads what the body asked, and a body
    # that does not parse would raise again in the middle of saying so.
    before_action :check_readable_body
  end

  private

  # Journalled here rather than where it is raised: a refusal never reaches the
  # gateway, so nothing else holds a trace of it.
  def refuse(key, reason, exchange: nil)
    reason = printable(reason)
    audit_trail.request_refused(**refused_request, reason:, exchange:)

    render_refusal(key, reason)
  end

  def render_refusal(key, reason)
    status = REFUSALS.fetch(key)
    response.set_header('WWW-Authenticate', bearer_challenge) if status == :unauthorized

    render json: { code: key, error: reason }, status:
  end

  def refuse_failure(result)
    error = result.error
    refuse(error[:key], failure_reason(result), exchange: result.exchange)
  end

  def failure_reason(result) = result.error[:errors].join(' ; ')

  def audit_trail = @audit_trail ||= AuditTrail.new

  # RFC 9110 §15.5.2: a 401 carries the challenge. RFC 6750 §3.1: an error code
  # only when a token was presented, none when the request carries no credentials.
  def bearer_challenge = bearer_token ? 'Bearer error="invalid_token"' : 'Bearer'

  # The token, and nowhere else: `Authorization: Bearer`.
  def bearer_token = request.authorization.to_s[/\ABearer +(\S+)\z/, 1]

  # A refusal pronounced before the token is opened and spent: whoever sent it
  # is nobody yet, and an anonymous caller would write into the exchange log as
  # many lines as it pleased. The application log takes it instead — without
  # the token, nor what a parser quoted of the body.
  def turn_away(key, reason)
    Rails.logger.info(LogLine.t('controllers.renders_contract_refusals.turned_away',
      code: key, verb: one_line(request.request_method), path: one_line(request.path),
      reason: one_line(reason)))

    render_refusal(key, printable(reason))
  end

  # One log line, whatever the caller put in its path or its token header: each
  # control character is written as its escape rather than as itself.
  def one_line(text) = printable(text).gsub(/[[:cntrl:]\u2028\u2029]/) { |c| c.dump[1..-2] }

  # Rails reads the query string and a form body before any callback, inside
  # the action's instrumentation, and raises out of the controller on whatever
  # it refuses to read there. A query string that is not UTF-8 is the same text,
  # refused the same way, as a null character in it.
  def process_action(...)
    super
  rescue ActionController::BadRequest
    return refuse_unreadable_text unless readable_query_string?

    turn_away(:unreadable_body, I18n.t('controllers.renders_contract_refusals.unreadable_parameters'))
  end

  def readable_query_string? = CGI.unescape(request.query_string).force_encoding(Encoding::UTF_8).valid_encoding?

  def check_readable_body
    return if readable?(request.parameters)

    refuse_unreadable_text
  rescue ActionDispatch::Http::Parameters::ParseError
    turn_away(:unreadable_body, I18n.t('controllers.renders_contract_refusals.unreadable_body'))
  end

  def refuse_unreadable_text = turn_away(:unreadable_body, I18n.t('controllers.renders_contract_refusals.unreadable_text'))

  # PostgreSQL stores no NUL in a text, and neither it nor JSON carries bytes
  # that are not UTF-8: a value holding either can be neither looked up, nor
  # journalled, nor answered.
  def readable?(value)
    case value
    when Hash then value.all? { |key, nested| readable?(key) && readable?(nested) }
    when Array then value.all? { |nested| readable?(nested) }
    when String then readable_text?(value)
    else true
    end
  end

  def readable_text?(text) = text.valid_encoding? && text.exclude?("\0")

  # What a refusal says may quote the caller's own bytes — a token header — and
  # neither the journals nor the JSON answer take them.
  def printable(reason) = reason.to_s.scrub.delete("\0")

  def check_feature_flag
    return if Settings.evidence_request_enabled?

    turn_away(:service_closed, I18n.t('controllers.renders_contract_refusals.service_closed'))
  end

  # Before any parameter is checked: a caller nobody registered learns nothing
  # of what its request would have been refused.
  def authenticate
    token = bearer_token
    return turn_away(:invalid_token, I18n.t('controllers.renders_contract_refusals.token_missing')) if token.nil?

    authentication = EvidenceRequest::Authenticate.call(token:)
    return turn_away(authentication.error[:key], failure_reason(authentication)) unless authentication.success?

    @requester = authentication.requester
    @beneficiary = authentication.beneficiary
    @reference = authentication.reference
    @fake_france_connect = authentication.fake_france_connect
  end
end
