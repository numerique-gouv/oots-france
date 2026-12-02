module FrenchDeclaration
  # What the administrator says of an evidence type France declares: its
  # wording in English and French, the formats its data service delivers, its
  # level of assurance and, on creation, the requirements it meets alone.
  class EvidenceTypeForm
    include ActiveModel::Model
    include ActiveModel::Attributes

    # The limit of the Commission's tool, kept so that a description typed
    # here stays readable there.
    DESCRIPTION_LIMIT = 512

    attribute :title_en, :string
    attribute :title_fr, :string
    attribute :description_en, :string
    attribute :description_fr, :string
    attribute :formats, default: -> { [] }
    attribute :level_of_assurance, :string
    attribute :requirements, default: -> { [] }

    # R-EB-SUB-C003 (FATAL): the title of a type names its language,
    # « Default choice "EN" ».
    validates :title_en, presence: true
    validates :description_en, :description_fr, length: { maximum: DESCRIPTION_LIMIT }
    # R-LCM-SUB-S100 (FATAL): one `sdg:DistributedAs` at least.
    validates :formats, presence: true
    validates :level_of_assurance, inclusion: { in: NaturalPerson::LEVELS_OF_ASSURANCE }
    validate :formats_known, :structured_formats_accompanied

    def self.from(evidence_type)
      service = evidence_type.data_service
      new(
        title_en: evidence_type.titles['EN'], title_fr: evidence_type.titles['FR'],
        description_en: evidence_type.descriptions['EN'], description_fr: evidence_type.descriptions['FR'],
        formats: service&.formats || [], level_of_assurance: service&.level_of_assurance,
      )
    end

    def formats=(value)
      super(Array(value).compact_blank)
    end

    def requirements=(value)
      super(Array(value).compact_blank)
    end

    # The wordings in the two languages the form holds, a blank one standing
    # for one to remove.
    def to_declared
      {
        titles: { 'EN' => title_en, 'FR' => title_fr }, descriptions: { 'EN' => description_en, 'FR' => description_fr },
        formats:, level_of_assurance:, requirements:,
      }
    end

    private

    def formats_known
      errors.add(:formats, :inclusion) if (formats - OotsMediaType::CODES).any?
    end

    # R-DSD-SUB_RF-C038 and C040 (FATAL): a structured format names its data
    # model unless a PDF or an image comes with it, and the form offers no
    # data model.
    def structured_formats_accompanied
      structured = formats & Declaration::DataService::CONFORMANCE_RULES.keys
      return if structured.empty? || (formats - structured).any?

      errors.add(:formats, :structured_alone, rules: structured.map { |format| Declaration::DataService::CONFORMANCE_RULES[format] }.join(', '))
    end
  end
end
