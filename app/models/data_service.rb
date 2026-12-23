# Chapter 4.5.1 has the `DataServiceEvidenceType` slot of a request « adopted
# from the QueryResponse of the Data Services Directory », so an outgoing
# request writes this there — all but the level of assurance, which the same
# chapter has a request omit.
class DataService
  include ActiveModel::Model
  include ActiveModel::Attributes
  include StrictValidation
  include Described

  # R-EDM-REQ-C026: a bare UUID, of either case since this rule carries the `i`
  # flag.
  IDENTIFIER = Uuid::PATTERN

  # R-EDM-REQ-C027. Its country segment is either an upper-case code of the
  # `OOTS_Country-CodeList`, or the lower-case `oots` the rule allows « for
  # testing purposes and agreed OOTS data models » — the case matters, that
  # rule carrying no `i` flag. Membership of the code list is not checked here:
  # the list is published by the Commission and fetched at run time
  # (`CodeListClient::COUNTRIES`), and the Schematron judges the message.
  CLASSIFICATION = %r{\Ahttps://sr(\.[a-zA-Z]+)?\.oots\.tech\.ec\.europa\.eu/evidencetypeclassifications/
                      (oots|[A-Z]{2})/[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\z}x

  # R-EDM-REQ-C118: a code of the `LanguageCode` list, all of which are two
  # upper-case letters. Optional, chapter 4.5.1 defining its absence.
  LANGUAGE = /\A[A-Z]{2}\z/

  # R-DSD-RESP-C010, which governs what the directory may publish, and not the
  # looser R-EDM-REQ-C034, which also tolerates the `distributions/` prefix of
  # the v1.0: this value is read from a directory answer, and what this pattern
  # lets through satisfies C034 by construction. Both rules accept an
  # environment midfix — `sr.acc.` on the acceptance instance.
  DATA_MODEL = %r{\Ahttps://sr(\.[a-zA-Z]+)?\.oots\.tech\.ec\.europa\.eu/datamodels/\S+\z}

  DISTRIBUTION_RULE = 'R-DSD-RESP-S027'.freeze

  attribute :id, :string
  attribute :evidence_type_classification, :string
  attribute :distribution_format, :string
  attribute :distribution_language, :string
  attribute :distribution_conforms_to, :string
  # R-DSD-RESP-S027 (FATAL) makes `sdg:DistributedAs` mandatory, so a directory
  # publishing none departs from the specification — which the three attributes
  # above cannot say, being nil alike for an element absent and one published
  # empty.
  attribute :distribution_published, :boolean, default: true
  attribute :level_of_assurance, :string

  attr_reader :descriptions, :details, :providers

  # Every `sdg:DistributedAs` the record publishes, in its order. Empty unless
  # built from a directory answer.
  attr_reader :distributions

  # The classifications the service was matched on, when the query carried the
  # user's answers to a `DSD:ERR:0005`.
  attr_reader :classifications

  validates :id, format: { with: IDENTIFIER, message: :format }
  validates :evidence_type_classification, format: { with: CLASSIFICATION, message: :format }
  # R-EDM-REQ-C032 makes `DistributedAs` mandatory, and a distribution without
  # its format says nothing.
  validates :distribution_format, presence: true
  validates :distribution_language, format: { with: LANGUAGE, message: :format }, allow_blank: true
  # Optional here whatever the format, and on the request built from it too:
  # R-EDM-REQ-C070 and C071 only say SHOULD. What the directory owes is
  # stricter — R-DSD-RESP-C067 forbids the value on an unstructured
  # distribution, C039 and C041 make it mandatory on an XML — resp. a JSON —
  # one unless an unstructured one is published too.
  validates :distribution_conforms_to, format: { with: DATA_MODEL, message: :format }, allow_blank: true
  # R-EDM-REQ-C029 and C031, the counterparts of C010 and C094 on this slot:
  # `lang` is mandatory on `sdg:Title` and `sdg:Description` alike.
  validate :wordings_name_their_language
  validate :classifications_conform

  # Chapter 4.5.1 §3.5 leaves the choice to the Evidence Requester (« selected
  # by the Evidence Requester during the DSD query process »). A portal that
  # names nothing is handed a document a person reads.
  def self.requested_format(formats)
    return EvidenceType::PDF if formats.include?(EvidenceType::PDF)

    formats.find { |format| Distribution::UNSTRUCTURED_FORMATS.include?(format) } || formats.first
  end

  def initialize(attributes = {})
    @descriptions = attributes.delete(:descriptions) || {}
    @details = attributes.delete(:details) || {}
    @providers = attributes.delete(:providers) || []
    @classifications = attributes.delete(:classifications) || []
    @distributions = attributes.delete(:distributions) || []
    super
  end

  # Chapter 4.5.1 §3.5 has « only distributions which the data service is able
  # to provide » requested.
  def requesting(format)
    chosen = distributions.find { |distribution| distribution.format == format }
    return if chosen.nil?

    DataService.new(
      **attributes.symbolize_keys,
      distribution_format: chosen.format, distribution_language: chosen.language,
      distribution_conforms_to: chosen.conforms_to,
      descriptions:, details:, providers:, classifications:, distributions:,
    )
  end

  def distribution_formats = distributions.filter_map(&:format)

  # R-DSD-RESP-C039 and C041 exempt a structured distribution the record also
  # publishes in an unstructured format.
  def data_model_required?(distribution) = distribution.structured? && distributions.none?(&:unstructured?)

  # Which of the two families of R-EDM-REQ-C107 the requested format falls in,
  # and so whether a data model may be written beside it. Unknown formats count
  # as unstructured, the rule being fatal in that direction alone.
  def structured_distribution? = Distribution::STRUCTURED_FORMATS.include?(distribution_format)

  private

  def classifications_conform
    invalid = classifications.reject(&:valid?)
    return if invalid.empty?

    errors.add(:base, :invalid_classification, errors: invalid.flat_map { |found| found.errors.full_messages }.join(', '))
  end

  def wordings_name_their_language
    return if descriptions.keys.all?(&:present?) && details.keys.all?(&:present?)

    errors.add(:base, :unlabelled_wording)
  end
end
