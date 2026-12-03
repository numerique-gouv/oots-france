# The entry point a French service provider calls to ask for a piece of
# evidence held in another member state: `POST /api/v1/demandes`, a JSON body,
# and the beneficiary token in `Authorization: Bearer`.
#
# The answer cannot come back on this connection: the gateway replies through a
# dispatcher running on its own schedule. So the caller receives the exchange
# identifier, which chapter 4.10 names as the way to tie a later reply to the
# request that caused it, and the evidence itself is delivered to the caller's
# own endpoint when it arrives.
#
# It receives the conversation identifier too. Chapter 4.4 lets the caller
# assign that one, to say that two requests are the same user's; one that does
# not needs the value back to lead its user through a second.
#
# Sending inline rather than from a job keeps the beneficiary token out of the
# queue, where it would be personal data written to disk.
#
# `ActionController::API`: the caller is a server, with no session and no
# cookie, and therefore no CSRF protection to disable.
class EvidenceRequestsController < ActionController::API
  include RendersContractRefusals

  TEXTS = %w[codeDemarche codePays idConversation idExigence idTypeJustificatif specification format].freeze
  FLAGS = %w[previsualisation exigenceHorsDemarche].freeze

  rescue_from EbmsError, with: :report_bad_request

  before_action :check_feature_flag
  with_options only: :create do
    before_action :authenticate
    before_action :check_types
    before_action :check_required
    before_action :check_country
    before_action :check_flags
    before_action :check_conversation_id
    before_action :check_provider_classifications
    before_action :check_specification
    before_action :check_format
    before_action :check_outside_procedure
  end
  before_action :authenticate_caller, only: :show

  def create
    result = EvidenceRequest::Fetch.call(**fetch_arguments)

    return refuse_failure(result) unless result.success?

    render json: ExchangeState.new(result.exchange).to_h, status: :accepted
  end

  def show
    exchange = called_exchange
    return render_refusal(:unknown_exchange, I18n.t('evidence_requests.unknown')) if exchange.nil?

    render json: ExchangeState.new(exchange).to_h
  end

  private

  # The call token, and not the beneficiary token: a reading names nobody, and
  # spends nothing. Its refusals are not journalled, a reading being neither an
  # exchange nor a request refused.
  def authenticate_caller
    token = bearer_token
    return render_refusal(:invalid_token, I18n.t('controllers.renders_contract_refusals.token_missing')) if token.nil?

    opened = EvidenceRequest::OpenCallToken.call(token:)
    return render_refusal(opened.error[:key], printable(opened.error[:errors].join(' ; '))) unless opened.success?

    @requester = opened.requester
    @call = opened.call
  end

  # Only an exchange France asked for, and for the requester that opened it:
  # one it answers, or another requester's, is as unknown as one never opened —
  # and so is any exchange but the one a narrowed token names.
  def called_exchange
    exchange_id = params.expect(:exchange_id)
    return unless @call.admits?(exchange_id)

    Exchange.find_by(exchange_id:, incoming: false, evidence_requester_id: @requester.id)
  end

  # The body as the JSON read it, which `permit` would have emptied of a list
  # or an object where a scalar is awaited.
  def sent = request.request_parameters

  def body
    @body ||= params.permit(*TEXTS, *FLAGS, classificationFournisseur: {})
  end

  # Upcased on the way in: both console filters upcase what they are asked, so
  # an `fr` stored as written would answer no search by country — on the very
  # log article 17 requires to be readable back. Read only as a string: every
  # refusal journals it, that of a malformed body included.
  def country_code
    code = body[:codePays]
    code.upcase if code.is_a?(String)
  end

  # What the caller asked, and whom `Authenticate` named: each step of the
  # chain gives itself the infrastructure it needs.
  #
  # `audit_trail` is still passed, and is the one exception: the refusals
  # `RendersContractRefusals` journals — the ones that never reach an
  # interactor — and the chain must write through the same trail.
  def fetch_arguments
    {
      requester: @requester,
      beneficiary: @beneficiary,
      reference: @reference,
      conversation_id: body[:idConversation],
      procedure_code: body[:codeDemarche],
      **asked_evidence,
      country_code:,
      provider_classification_answers:,
      requested_specification: EdmSpecification.find(body[:specification]),
      preview_possible: preview_possible?,
      outside_procedure: outside_procedure?,
      audit_trail:,
    }
  end

  # The requirement and the evidence type the caller may name, each the whole
  # identifier the Evidence Broker publishes, and the format it may ask the
  # evidence in, a code of `OOTSMediaTypes`.
  def asked_evidence
    { requirement_id: body[:idExigence], evidence_type_id: body[:idTypeJustificatif],
      requested_format: body[:format].presence }
  end

  # The user's answers to the questions a `DSD:ERR:0005` asks, by the UUID of
  # each, which only the screens of the demonstration set — chapter 3.1.4
  # §4.4.3.3.
  def provider_classification_answers = body[:classificationFournisseur].to_h

  # Absent, the preview is offered: chapter 4.5.1 §2.6 makes
  # `PossibilityForPreview` mandatory and gives it no default, and the SDG
  # regulation, article 14(3)(f), makes previewing the user's right.
  def preview_possible? = body[:previsualisation] != false

  # The requirement named in `idExigence` resolved by the second query of the
  # Evidence Broker alone, whether or not the broker ties it to `codeDemarche` —
  # chapter 3.2.4 §4.3 bases that query « on a requirement that is known to the
  # Procedure Portal ». The screens of the demonstration set it, the way they
  # set `specification`; a French procedure has no reason to.
  def outside_procedure? = body[:exigenceHorsDemarche] == true

  def refused_request
    { requester_id: @requester&.id, procedure_code: body[:codeDemarche], country_code: }
  end

  # A JSON body may carry a number or a list where a text is awaited, which
  # nothing past this point could be asked of.
  def check_types
    malformed = TEXTS.reject { |name| sent[name].nil? || sent[name].is_a?(String) }
    return if malformed.empty?

    refuse(:parameter_invalid, I18n.t('evidence_requests.text_invalid', names: malformed.join(', ')))
  end

  def check_required
    missing = %w[codeDemarche codePays].select { |name| body[name].blank? }
    return if missing.empty?

    refuse(:parameter_missing, I18n.t('evidence_requests.parameter_missing', names: missing.join(', ')))
  end

  def check_country
    return if CountryIdentificationCode.valid?(country_code)

    refuse(:unknown_country, I18n.t('evidence_requests.country_unknown', code: body[:codePays]))
  end

  # A JSON boolean, or absent. A string read as true would silently take from
  # the caller the exemption it believes it declared; read as false, the user's
  # preview.
  def check_flags
    malformed = FLAGS.reject { |name| sent[name].in?([nil, true, false]) }
    return if malformed.empty?

    refuse(:parameter_invalid, I18n.t('evidence_requests.flag_invalid', names: malformed.join(', ')))
  end

  # `R-EDM-ebMS-017` requires a UUID, and the rule is FATAL: a value of another
  # shape would travel in the header of every message of this exchange. Refused
  # here rather than on the way out, so that no directory is called for a
  # request that cannot be sent.
  def check_conversation_id
    supplied = body[:idConversation]
    return if supplied.blank? || supplied.match?(Exchange::UUID)

    refuse(:conversation_invalid, I18n.t('evidence_requests.conversation_invalid'))
  end

  # `R-EDM-REQ-C019` (FATAL) makes the identifier of a classification a UUID,
  # and each answer is named by one: refused here, like the conversation above,
  # rather than written into a slot the correspondent would refuse.
  #
  # Each answer is a value, and one that is not blank: `R-EDM-REQ-C023` (FATAL)
  # refuses an empty `sdg:SupportedValue`.
  def check_provider_classifications
    asked = params[:classificationFournisseur]
    return if asked.nil?
    return if asked.is_a?(ActionController::Parameters) &&
              EvidenceProviderClassification.well_formed_answers?(provider_classification_answers)

    refuse(:provider_classification_invalid, I18n.t('evidence_requests.provider_classification_invalid'))
  end

  # The line a caller may ask for, with the values chapter 3.1.4 §4.2.2 gives
  # the `specification` parameter of the DSD query, and only those France
  # speaks.
  def check_specification
    supplied = body[:specification]
    return if supplied.nil? || EdmSpecification.find(supplied)

    refuse(:specification_invalid,
      I18n.t('evidence_requests.specification_invalid', spoken: EdmSpecification.identifiers.join(', ')))
  end

  # The distribution a caller may name, among the codes of `OOTSMediaTypes`
  # alone: `R-EDM-REQ-C033` (FATAL) holds the `sdg:Format` of a request to that
  # list.
  def check_format
    supplied = body[:format]
    return if supplied.blank? || OotsMediaType.valid?(supplied)

    refuse(:format_invalid, I18n.t('evidence_requests.format_invalid', spoken: OotsMediaType::CODES.join(', ')))
  end

  # Asked outside its procedure, a requirement is all there is to start from,
  # and the procedure is no longer vetted by the Evidence Broker's first query:
  # a code `R-EDM-REQ-C003` (FATAL) refuses would otherwise travel as far as the
  # `Procedure` slot.
  def check_outside_procedure
    return unless outside_procedure?

    if body[:idExigence].blank?
      refuse(:parameter_missing, I18n.t('evidence_requests.outside_procedure.requirement_required'))
    elsif !ProcedureCode.admitted?(body[:codeDemarche])
      refuse(:unknown_procedure, I18n.t('evidence_requests.outside_procedure.procedure_invalid'))
    end
  end

  def report_bad_request(error) = refuse(:bad_request, error.message)
end
