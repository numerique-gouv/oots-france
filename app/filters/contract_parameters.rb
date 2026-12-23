class ContractParameters
  Refusal = Data.define(:key, :reason)

  REQUIRED = %w[procedureCode countryCode].freeze

  # By the UUID of each question — chapter 3.1.4 §4.4.3.3.
  def self.well_formed_answers?(asked)
    asked.is_a?(ActionController::Parameters) &&
      EvidenceProviderClassification.well_formed_answers?(asked.to_unsafe_h)
  end

  def initialize(params, texts:, outside_procedure:)
    @params = params
    @texts = texts
    @outside_procedure = outside_procedure
  end

  # Upcased: the console filters upcase what they are asked, and the log of article 17 must answer
  # them.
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

  # Outside its procedure, the procedure is no longer vetted by the Evidence Broker's first query,
  # and the request would carry a code `R-EDM-REQ-C003` (FATAL) refuses in its `Procedure` slot.
  # The resolution refuses it too, its answer being the one a request with the same parameters
  # would get.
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
