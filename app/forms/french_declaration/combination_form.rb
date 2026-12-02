module FrenchDeclaration
  # A combination of several evidence types France declares that meet one
  # requirement together. Named, as the Commission's tool names them.
  class CombinationForm
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :name_en, :string
    attribute :evidence_type_ids, default: -> { [] }

    validates :name_en, presence: true
    validates :evidence_type_ids, length: { minimum: 2 }

    def self.from(combination)
      new(name_en: combination.names['EN'], evidence_type_ids: combination.evidence_types.map { |type| type.id.to_s })
    end

    def evidence_type_ids=(value)
      super(Array(value).compact_blank.uniq)
    end

    def evidence_types = Declared::EvidenceType.where(id: evidence_type_ids).to_a
  end
end
