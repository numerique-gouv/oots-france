module Demo
  # One walk through the demonstration procedure, from the authentication that
  # opened it to the identification that replaces it.
  #
  # Chapter 4.4 §4.3.2 puts the boundary in the portal's hands — « The Procedure
  # Portal defines session boundaries and determines which actions belong to the
  # same user journey » —, and the journey is what the register of the
  # procedure (`Demo::Request`) and its added cards (`Demo::Card`) are kept
  # under. The conversation is OOTS-France's to name: the request card sends no
  # `idConversation`, and chapter 4.7 §2.5.1 has « The initial ConversationId for
  # a conversation MAY be assigned by the Online Procedure Portal or its
  # Intermediary Platform ».
  #
  # Frozen by both factories: an instance is written once, when the
  # authentication opens it, and read for the rest of the session. Identifying
  # anew drops what the previous journey asked for, whoever comes back.
  class Journey
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :id, :string
    # The line every request of the walk goes out in, chosen before the
    # identification and kept until the next one.
    attribute :specification, EdmSpecification::Type.new
    # The procedure every request of the walk goes out under, chosen with the
    # line and kept as long.
    attribute :procedure_code, :string

    validates :id, :specification, :procedure_code, presence: true
    validates :procedure_code, inclusion: { in: ProcedureCode::ADMITTED }, allow_blank: true

    # The journey an identification opens, under an identifier `UuidGenerator`
    # draws, injected so a spec can freeze it.
    def self.opened(specification:, procedure_code:, uuid: UuidGenerator.new)
      new(id: uuid.next, specification:, procedure_code:).freeze
    end

    # The session cookie holds a plain hash and gives back string keys — and it
    # outlives the shape this class had when it was written, as
    # `Demo::UserIdentity` says of its own. A session this class can no longer
    # read is no session, and the pages that rest on it send the user back to
    # identify themself.
    def self.from_session(stored)
      stored.nil? ? nil : new(stored.symbolize_keys).freeze
    rescue ActiveModel::UnknownAttributeError
      nil
    end

    def to_session = attributes.merge('specification' => specification&.identifier).compact
  end
end
