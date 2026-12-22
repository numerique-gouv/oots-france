# What the administrator says of one French evidence type: its wording in
# English and French, the formats its data service delivers, and its level of
# assurance. `published` are the distributions its service publishes, empty for
# a type yet to be added: what the form keeps of them is judged against them.
#
# Added to a requirement, the type may instead be one France already
# publishes: `offered` maps the classification of each such type to its name,
# and when the administrator's `choice` is `REUSE`, `reused` is one of those
# classifications and nothing else is typed.
class EvidenceTypeForm
  include ActiveModel::Model
  include ActiveModel::Attributes

  # The limit of the Commission's tool, kept so that a description typed here
  # stays readable there.
  DESCRIPTION_LIMIT = 512

  READ_FIRST = %w[application/pdf application/json application/xml image/png].freeze
  # Every code of `OotsMediaType`, those a person reads first ahead of the rest.
  FORMATS = OotsMediaType::CODES.sort_by { |format| READ_FIRST.index(format) || READ_FIRST.size }.freeze

  attribute :title_en, :string
  attribute :title_fr, :string
  attribute :description_en, :string
  attribute :description_fr, :string
  attribute :formats, default: -> { [] }
  attribute :level_of_assurance, :string
  attribute :choice, :string
  attribute :reused, :string

  REUSE = 'reuse'.freeze
  CREATE = 'create'.freeze

  attr_reader :published, :offered

  with_options unless: :reusing? do
    # R-EB-SUB-C003 (FATAL): the title of a type names its language, « Default
    # choice "EN" ».
    validates :title_en, presence: true
    validates :description_en, :description_fr, length: { maximum: DESCRIPTION_LIMIT }
    # R-LCM-SUB-S100 (FATAL): one `sdg:DistributedAs` at least.
    validates :formats, presence: true
    validates :level_of_assurance, inclusion: { in: NaturalPerson::LEVELS_OF_ASSURANCE }
    validate :formats_known, :structured_formats_accompanied, :modelled_formats_kept
  end
  validates :choice, inclusion: { in: [REUSE, CREATE] }, allow_nil: true
  validates :reused, inclusion: { in: ->(form) { form.offered.keys } }, if: :reusing?

  def initialize(published: [], offered: {}, **attributes)
    @published = published
    @offered = offered
    super(**attributes)
  end

  # Filled from what the directories publish of the type and its one service.
  def self.from(evidence_type, data_service)
    new(
      published: data_service.distributions,
      title_en: evidence_type.titles['EN'], title_fr: evidence_type.titles['FR'],
      description_en: evidence_type.descriptions['EN'], description_fr: evidence_type.descriptions['FR'],
      formats: data_service.distributions.pluck('format').uniq, level_of_assurance: data_service.level_of_assurance,
    )
  end

  def formats=(value)
    super(Array(value).compact_blank)
  end

  def reusing? = choice == REUSE

  def reused_type = (reused if reusing?)

  def reused_name = (offered[reused] if reusing?)

  # What `Declaration::Revision` applies, a blank wording standing for one to
  # remove; nothing for a type taken up as published.
  def wording
    return {} if reusing?

    {
      titles: { 'EN' => title_en, 'FR' => title_fr }, descriptions: { 'EN' => description_en, 'FR' => description_fr },
      formats:, level_of_assurance:,
    }
  end

  private

  def formats_known
    errors.add(:formats, :inclusion) if (formats - OotsMediaType::CODES).any?
  end

  # R-DSD-SUB_RF-C038 and C040 (FATAL): a structured format names its data
  # model unless a PDF or an image comes with it. The form types no data model:
  # only one the service already publishes can stand in for it.
  def structured_formats_accompanied
    rules = Declaration::DataService::CONFORMANCE_RULES
    structured = formats & rules.keys
    return if structured.empty? || (formats - structured).any? || structured.all? { |format| modelled?(format) }

    errors.add(:formats, :structured_alone, rules: rules.values_at(*structured).join(', '))
  end

  # A format published with a data model is not withdrawn from here: nothing
  # here types a data model, and chapter 3.2.5 §5.4.2 wants a format the type
  # declares provided by one provider at least.
  def modelled_formats_kept
    withdrawn = published.filter_map { |distribution| distribution['format'] if distribution['conforms_to'].present? }.uniq - formats
    errors.add(:formats, :modelled_withdrawn, formats: withdrawn.join(', ')) if withdrawn.any?
  end

  def modelled?(format) = published.any? { |distribution| distribution['format'] == format && distribution['conforms_to'].present? }
end
