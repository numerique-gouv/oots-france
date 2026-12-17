# What the requester contract checks of a request before acting on it, on the
# resolution as on the evidence request: each check answers nothing when the
# parameters pass it, or the refusal the route renders. Each route calls them
# in its own order, and alone knows whether a refusal is journalled.
#
# The parameters are those Rails read, the query string and a JSON body alike.
# `outside_procedure` is read by each route its own way — a JSON boolean on the
# request, a present key in the resolution's query string.
class ContractParameters
  Refusal = Data.define(:key, :reason)

  REQUIRED = %w[procedureCode countryCode].freeze

  # A set of answers to the questions a `DSD:ERR:0005` asks, by the UUID of
  # each question — chapter 3.1.4 §4.4.3.3.
  def self.well_formed_answers?(asked)
    asked.is_a?(ActionController::Parameters) &&
      EvidenceProviderClassification.well_formed_answers?(asked.to_unsafe_h)
  end

  def initialize(params, texts:, outside_procedure:)
    @params = params
    @texts = texts
    @outside_procedure = outside_procedure
  end

  # Upcased: the console filters upcase what they are asked, and the log of
  # article 17 must answer them. Read only as a text: a route may need it to
  # refuse a request whose country is no text.
  def country_code
    code = params[:countryCode]
    code.upcase if code.is_a?(String)
  end

  # A JSON body may carry a number or a list where a text is awaited, and a
  # query string may repeat a parameter as a list or nest it as an object.
  def texts_refusal
    malformed = texts.reject { |name| params[name].nil? || params[name].is_a?(String) }
    return if malformed.empty?

    refusal(:parameter_invalid, I18n.t('filters.contract_parameters.text_invalid', names: malformed.join(', ')))
  end

  def missing_refusal
    absent = REQUIRED.select { |name| params[name].blank? }
    return if absent.empty?

    refusal(:parameter_missing, I18n.t('filters.contract_parameters.parameter_missing', names: absent.join(', ')))
  end

  def country_refusal
    return if CountryIdentificationCode.valid?(country_code)

    refusal(:unknown_country, I18n.t('filters.contract_parameters.country_unknown', code: params[:countryCode]))
  end

  # The values chapter 3.1.4 §4.2.2 gives the `specification` parameter of the
  # DSD query, and only those France speaks.
  def specification_refusal
    supplied = params[:specification]
    return if supplied.nil? || EdmSpecification.find(supplied)

    refusal(:specification_invalid,
      I18n.t('filters.contract_parameters.specification_invalid', spoken: EdmSpecification.identifiers.join(', ')))
  end

  # Asked outside its procedure, a requirement is all there is to start from,
  # and the procedure is no longer vetted by the Evidence Broker's first query.
  # The request would carry a code `R-EDM-REQ-C003` (FATAL) refuses in its
  # `Procedure` slot; the resolution refuses it too, its answer being the one a
  # request made with the same parameters would get.
  def outside_procedure_refusal
    return unless outside_procedure

    if params[:requirementId].blank?
      refusal(:parameter_missing, I18n.t('filters.contract_parameters.outside_procedure.requirement_required'))
    elsif !ProcedureCode.admitted?(params[:procedureCode])
      refusal(:unknown_procedure, I18n.t('filters.contract_parameters.outside_procedure.procedure_invalid'))
    end
  end

  private

  attr_reader :params, :texts, :outside_procedure

  def refusal(key, reason) = Refusal.new(key:, reason:)
end
