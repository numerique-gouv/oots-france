module Demo
  # Chapter 4.4 §4.3.2 puts the boundary in the portal's hands — « The Procedure
  # Portal defines session boundaries and determines which actions belong to the
  # same user journey ». The conversation is OOTS-France's to name: the request
  # card sends no `conversationId`, and chapter 4.7 §2.5.1 has « The initial
  # ConversationId for a conversation MAY be assigned by the Online Procedure
  # Portal or its Intermediary Platform ».
  class Journey
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :id, :string
    attribute :specification, EdmSpecification::Type.new
    attribute :procedure_code, :string

    validates :id, :specification, :procedure_code, presence: true
    validates :procedure_code, inclusion: { in: ProcedureCode::ADMITTED }, allow_blank: true

    def self.opened(specification:, procedure_code:, uuid: UuidGenerator.new)
      new(id: uuid.next, specification:, procedure_code:).freeze
    end

    # The session cookie gives back string keys, and outlives the shape of this
    # class: a session it can no longer read is no session.
    def self.from_session(stored)
      stored.nil? ? nil : new(stored.symbolize_keys).freeze
    rescue ActiveModel::UnknownAttributeError
      nil
    end

    def to_session = attributes.merge('specification' => specification&.identifier).compact
  end
end
