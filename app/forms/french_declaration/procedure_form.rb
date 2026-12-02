module FrenchDeclaration
  # A French procedure: its code, its title, and the requirements it rests
  # on.
  class ProcedureForm
    include ActiveModel::Model
    include ActiveModel::Attributes

    # R-EB-SUB-C023 (FATAL): « MUST be part of the code list 'Procedures'.
    # For testing purposes the code '00' can be used. »
    TEST_CODE = '00'.freeze

    attribute :procedure_code, :string
    attribute :title_en, :string
    attribute :title_fr, :string
    attribute :requirements, default: -> { [] }

    attr_accessor :codes

    # R-EB-SUB-C017 (FATAL): the title of a procedure names its language,
    # « Default choice "EN" ».
    validates :title_en, presence: true
    validates :procedure_code, inclusion: { in: ->(form) { form.codes } }
    # The Evidence Broker publishes a procedure only under a requirement it
    # rests on (chapter 3.2.4): one resting on none would never be read back.
    validates :requirements, length: { minimum: 1 }

    def self.from(procedure)
      new(procedure_code: procedure.procedure_code, title_en: procedure.titles['EN'], title_fr: procedure.titles['FR'],
        requirements: procedure.requirements.map(&:identifier))
    end

    def requirements=(value)
      super(Array(value).compact_blank)
    end

    def to_declared = { procedure_code:, titles: { 'EN' => title_en, 'FR' => title_fr }, requirements: }
  end
end
