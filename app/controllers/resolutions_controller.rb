# What the directories publish for a procedure in a country, before any
# request: `GET /api/v1/resolution`, so that a portal lets its user choose the
# evidence and confirm its provider before anything is sent — chapter 1 §2,
# requirements 24, 26 and 27.
#
# No token and no exchange: the answer is read from the public directories,
# and nothing the user is asked has been given yet. No refusal is journalled
# either, the log of article 17 holding exchanges and the requests refused, and
# this being neither.
class ResolutionsController < ActionController::API
  include RendersContractRefusals

  TEXTS = %w[codeDemarche codePays idExigence].freeze
  RATE_WINDOW = 1.minute

  before_action :check_open
  before_action :check_types
  before_action :check_required
  before_action :check_country
  before_action :check_provider_classifications

  def show
    result = PortalResolution::Resolve.call(procedure_code:, country_code:,
      requirement_id: params[:idExigence].presence, provider_classification_answers:)
    return render_refusal(result.error[:key], result.error[:errors].join(' ; ')) unless result.success?

    render json: answer(result)
  end

  private

  # Before `super` rather than through Rails' `rate_limit`, a `before_action`:
  # `ActionController::Instrumentation` reads the parameters before any
  # callback, and an unreadable query string would be refused as such instead
  # of counted.
  def process_action(...)
    return refuse_rate if rate_exceeded?

    super
  end

  def rate_exceeded?
    count = Rails.cache.increment("rate-limit:#{controller_path}:#{request.remote_ip}", 1, expires_in: RATE_WINDOW)
    count.to_i > Settings.resolution_rate_limit
  end

  # RFC 6585 §4. `Retry-After` is the whole window: the store does not report
  # how long the key has left.
  def refuse_rate
    response.set_header('Retry-After', RATE_WINDOW.to_i.to_s)
    render_refusal(:too_many_requests, I18n.t('controllers.resolutions.too_many_requests'))
  end

  def procedure_code = params.expect(:codeDemarche)

  def country_code = params.expect(:codePays).upcase

  def answer(result)
    ResolutionAnswer.new(procedure_code:, country_code:, requirements: result.requirements,
      combinations: result.combinations, outcomes: result.outcomes).to_h
  end

  # The user's answers to the questions a `DSD:ERR:0005` asked, by evidence
  # type identifier then by question UUID: chapter 3.1.4 §4.4.3.3 has the
  # query asked again with « a new query parameter for every
  # EvidenceProviderClassification element ».
  def provider_classification_answers = params[:classificationFournisseur]&.to_unsafe_h || {}

  def check_open
    return if Settings.evidence_request_enabled?

    render_refusal(:service_closed, I18n.t('controllers.renders_contract_refusals.service_closed'))
  end

  # A query string may repeat a parameter as a list or nest it as an object.
  def check_types
    malformed = TEXTS.reject { |name| params[name].nil? || params[name].is_a?(String) }
    return if malformed.empty?

    render_refusal(:parameter_invalid, I18n.t('evidence_requests.text_invalid', names: malformed.join(', ')))
  end

  def check_required
    missing = %w[codeDemarche codePays].select { |name| params[name].blank? }
    return if missing.empty?

    render_refusal(:parameter_missing, I18n.t('evidence_requests.parameter_missing', names: missing.join(', ')))
  end

  def check_country
    return if CountryIdentificationCode.valid?(country_code)

    render_refusal(:unknown_country, I18n.t('evidence_requests.country_unknown', code: params[:codePays]))
  end

  # By evidence type, then by question: the shape of the answers the
  # request takes, one level deeper.
  def check_provider_classifications
    asked = params[:classificationFournisseur]
    return if asked.nil? || (keyed_by_evidence_type?(asked) && asked.values.all? { |answers| well_formed?(answers) })

    render_refusal(:provider_classification_invalid, I18n.t('controllers.resolutions.provider_classification_invalid'))
  end

  def keyed_by_evidence_type?(asked) = asked.is_a?(ActionController::Parameters) && asked.keys.all?(&:present?)

  def well_formed?(answers)
    answers.is_a?(ActionController::Parameters) && EvidenceProviderClassification.well_formed_answers?(answers.to_unsafe_h)
  end

  def refuse_unreadable(_detail, reason) = render_refusal(:unreadable_body, reason)
end
