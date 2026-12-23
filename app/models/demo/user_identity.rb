module Demo
  # The minimum data set is held in the vocabulary FranceConnect+ publishes it
  # in; translating it is the requester's job, at the other end of the
  # beneficiary token.
  class UserIdentity
    include ActiveModel::Model
    include ActiveModel::Attributes
    include EidasIdentified

    # `amr` contains `eidas` for an identity of another Member State, `fc` for
    # a French pivot identity — the portal's own vocabulary, which no chapter
    # names.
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
    # Mandatory like the ID Token and for its reason: the sign-out happens
    # minutes later, and the identity the browser kept is all that is left to
    # say whose session to end.
    attribute :france_connect, :string

    validates :given_name, :family_name, :birthdate, :level_of_assurance, :subject, :id_token,
      :france_connect, presence: true
    # `R-EDM-REQ-C036` and `C037` (both FATAL): the level travels in the request
    # and belongs to `LevelsOfAssurance-CodeList`.
    validates :level_of_assurance,
      inclusion: { in: NaturalPerson::LEVELS_OF_ASSURANCE, admitted: NaturalPerson::LEVELS_OF_ASSURANCE.join(', ') },
      allow_blank: true
    # `YYYY-MM-DD`, which `R-EDM-REQ-C043` (FATAL) imposes on `sdg:DateOfBirth`
    # and which is the form FranceConnect+ publishes `birthdate` in.
    validates :birthdate, format: { with: /\A\d{4}-\d{2}-\d{2}\z/, message: :format }, allow_blank: true
    # Held in the portal's own lower case, which is what `BeneficiaryToken`
    # translates at the other end and refuses outside of: a value the requester
    # could not carry is refused here, where the operator can still read why.
    validates :gender,
      inclusion: { in: BeneficiaryToken::GENDERS.keys, admitted: BeneficiaryToken::GENDERS.keys.join(', ') },
      allow_blank: true

    # A cookie outlives the shape of this class: an attribute removed or renamed
    # makes `new` raise, on the sign-out path as much as on the form, and a
    # cookie this class cannot read holds no identity.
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
