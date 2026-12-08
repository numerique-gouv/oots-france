# The refusals of the requester contract, `/api/v1/demandes`, and how each is
# rendered: a JSON carrying `code`, a stable name an integration programs
# against, and `erreur`, a sentence a person reads. One reason, one code; the
# same reason, the same code on every route.
#
# The statuses: neither the gateway nor the central directories are the
# caller's to fix, and a 422 would blame them for an outage upstream — while a
# configuration this deployment cannot build a message from is upstream of
# nobody, and would send the caller correcting a request that was never in
# question. Anything else in the request is theirs.
module RendersContractRefusals
  extend ActiveSupport::Concern

  Refusal = Data.define(:code, :status)

  REFUSALS = {
    service_closed: Refusal.new('service_ferme', :not_implemented),
    unreadable_body: Refusal.new('corps_illisible', :bad_request),
    invalid_token: Refusal.new('jeton_invalide', :unauthorized),
    requester_keys_unreachable: Refusal.new('cles_requeteur_injoignables', :bad_gateway),
    unknown_requester: Refusal.new('requeteur_inconnu', :forbidden),
    procedure_not_registered: Refusal.new('demarche_non_inscrite', :forbidden),
    exemption_not_declared: Refusal.new('dispense_non_declaree', :unprocessable_content),
    unknown_exchange: Refusal.new('demande_inconnue', :not_found),
    evidence_erased: Refusal.new('document_efface', :gone),
    evidence_not_arrived: Refusal.new('document_pas_arrive', :not_found),
    evidence_not_held: Refusal.new('document_non_garde', :not_found),
    parameter_missing: Refusal.new('parametre_manquant', :unprocessable_content),
    parameter_invalid: Refusal.new('parametre_invalide', :unprocessable_content),
    unknown_procedure: Refusal.new('demarche_inconnue', :unprocessable_content),
    unknown_country: Refusal.new('pays_inconnu', :unprocessable_content),
    unknown_requirement: Refusal.new('exigence_inconnue', :unprocessable_content),
    provider_classification_invalid: Refusal.new('classification_invalide', :unprocessable_content),
    common_services_refused: Refusal.new('annuaires_injoignables', :bad_gateway),
    conversation_invalid: Refusal.new('conversation_invalide', :unprocessable_content),
    specification_invalid: Refusal.new('specification_invalide', :unprocessable_content),
    format_invalid: Refusal.new('format_invalide', :unprocessable_content),
    no_evidence_type: Refusal.new('aucun_justificatif', :unprocessable_content),
    unknown_evidence_type: Refusal.new('justificatif_inconnu', :unprocessable_content),
    evidence_type_unchosen: Refusal.new('justificatif_non_choisi', :unprocessable_content),
    format_not_published: Refusal.new('format_non_publie', :unprocessable_content),
    no_provider: Refusal.new('fournisseur_introuvable', :unprocessable_content),
    # The directory waits on the user's answer to a question, which the caller
    # reads on the resolution: the state is upstream of the request, not a fault
    # in it.
    provider_classification_required: Refusal.new('classification_requise', :bad_gateway),
    invalid_directory_entry: Refusal.new('annuaire_incoherent', :bad_gateway),
    unsupported_specification: Refusal.new('specification_non_parlee', :bad_gateway),
    unannounced_specification: Refusal.new('specification_non_annoncee', :unprocessable_content),
    gateway_refused: Refusal.new('passerelle_refusee', :bad_gateway),
    invalid_configuration: Refusal.new('configuration_invalide', :internal_server_error),
    bad_request: Refusal.new('requete_invalide', :unprocessable_content),
    preview_not_awaited: Refusal.new('previsualisation_non_attendue', :conflict),
    resume_location_invalid: Refusal.new('adresse_retour_invalide', :unprocessable_content),
    provider_classifications_incomplete: Refusal.new('classification_incomplete', :unprocessable_content),
    too_many_requests: Refusal.new('trop_de_requetes', :too_many_requests),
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
    refusal = REFUSALS.fetch(key)
    response.set_header('WWW-Authenticate', bearer_challenge) if refusal.status == :unauthorized

    render json: { code: refusal.code, erreur: reason }, status: refusal.status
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
      code: REFUSALS.fetch(key).code, verb: one_line(request.request_method), path: one_line(request.path),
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
  end
end
