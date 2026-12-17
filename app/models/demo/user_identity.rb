module Demo
  # The user of the demonstration procedure, as the authentication gave them.
  #
  # Not a `NaturalPerson`: that one is the subject a request is *about*, read
  # from a beneficiary token and written into an ebMS message. This one is what
  # an authentication attested — it carries the pseudonym FranceConnect+ hands
  # each service provider, the ID Token that ends the session, which
  # FranceConnect+ attested it, and where the identity came from, none of which
  # a request has any use for. The overlap is
  # the minimum data set, and it is held here in the vocabulary FranceConnect+
  # publishes it in; translating it is the requester's job, at the other end of
  # the beneficiary token.
  #
  # Personal data, and it is never persisted: it lives in the browser alone,
  # encrypted in cookies of its own beside the session (`DemoIdentityCookie`),
  # and goes with the session when the operator signs out.
  class UserIdentity
    include ActiveModel::Model
    include ActiveModel::Attributes
    include EidasIdentified

    # `amr` contains `eidas` for an identity of another Member State, `fc` for a
    # French pivot identity — the portal's own vocabulary, which no chapter
    # names. Only the first has a button, so only the first is named here; what
    # a French user would mean for the request belongs to the project.
    EUROPEAN = 'eidas'.freeze

    attribute :given_name, :string
    attribute :family_name, :string
    attribute :birthdate, :string
    attribute :eidas_identifier, :string
    attribute :level_of_assurance, :string
    attribute :gender, :string
    attribute :place_of_birth, :string
    attribute :provenance, :string
    attribute :subject, :string
    attribute :id_token, :string
    # Which FranceConnect+ attested this identity, by the name
    # `Settings::FRANCE_CONNECT` declares it under. Mandatory like the ID Token
    # and for its reason: the sign-out happens minutes later, and the identity
    # the browser kept is all that is left to say whose session to end.
    attribute :france_connect, :string

    validates :given_name, :family_name, :birthdate, :level_of_assurance, :subject, :id_token,
      :france_connect, presence: true
    # `R-EDM-REQ-C036` and `C037` (both FATAL): the level travels in the request
    # and belongs to `LevelsOfAssurance-CodeList`. Read from `NaturalPerson`,
    # which already holds the three codes for the other direction.
    validates :level_of_assurance,
      inclusion: { in: NaturalPerson::LEVELS_OF_ASSURANCE, admitted: NaturalPerson::LEVELS_OF_ASSURANCE.join(', ') },
      allow_blank: true
    # `YYYY-MM-DD`, which `R-EDM-REQ-C043` (FATAL) imposes on `sdg:DateOfBirth`
    # and which is the form FranceConnect+ publishes `birthdate` in.
    validates :birthdate, format: { with: /\A\d{4}-\d{2}-\d{2}\z/, message: :format }, allow_blank: true
    # Held in the portal's own lower case, which is what `BeneficiaryToken`
    # translates at the other end and refuses outside of: a value the requester
    # could not carry is refused here, where the operator can still read why.
    # `birthplace` gets no such rule — it is free text, and shown as it came.
    validates :gender,
      inclusion: { in: BeneficiaryToken::GENDERS.keys, admitted: BeneficiaryToken::GENDERS.keys.join(', ') },
      allow_blank: true

    # The cookie holds a plain hash and gives back string keys — and it
    # outlives the shape this class had when it was written. An attribute since
    # removed or renamed would make `new` raise, on the sign-out path as much as
    # on the form: a cookie this class can no longer read holds no identity, which
    # is what both callers already do with `nil`.
    def self.from_cookie(stored)
      stored.nil? ? nil : new(stored.symbolize_keys)
    rescue ActiveModel::UnknownAttributeError
      nil
    end

    def to_cookie = attributes.compact

    def identified? = eidas_identifier.present?

    def attested_by_the_fake? = france_connect == FranceConnectInstance::FAKE
  end
end
