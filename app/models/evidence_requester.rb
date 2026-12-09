# The French service provider asking for a piece of evidence — C1 of the
# four-corner model, on whose behalf the Evidence Requester issues the request.
#
# A French one also carries the two addresses its registration declares — where
# its own JWKS lives, the beneficiary token being signed by the requester, and
# where it receives the evidence, nil where it withdraws it instead — and the
# procedures it may ask under.
class EvidenceRequester
  include ActiveModel::Model
  include ActiveModel::Attributes
  include StrictValidation

  REQUESTER = 'ER'.freeze
  INTERMEDIARY_PLATFORM = 'IP'.freeze

  # The `AgentClassification` code list deprived of `EP` and `ERRP`, which
  # `R-EDM-REQ-C014` excludes from a request word for word — « The codes 'EP'
  # and 'ERRP' shall not be used by this transaction » — leaving exactly the two
  # above.
  CLASSIFICATIONS = [REQUESTER, INTERMEDIARY_PLATFORM].freeze

  attribute :id, :string
  attribute :name, :string
  attribute :jwks_url, :string
  attribute :delivery_url, :string
  attribute :procedure_codes, default: -> { [] }
  attribute :preview_exemptions, default: -> { [] }
  # Set by a registration where this deployment runs over TLS: the two
  # addresses are then called only on a public host (`PublicHost`).
  attribute :public_hosts_only, :boolean, default: false
  attribute :type_id, :string
  attribute :language, :string

  attr_accessor :address

  validates :id, presence: true

  def withdraws_evidence? = delivery_url.nil?

  def initialize(attributes = {})
    @address = attributes.delete(:address) || Address.new
    super
  end

  # A named constructor, and not a default in `initialize`: the same class is
  # built from foreign messages, where a missing `schemeID` would then relabel
  # a foreign party as a French SIRET holder — a *valid* identity, which
  # nothing downstream catches before it travels back out.
  def self.french(id:, name:, **registration)
    new(id:, name:, **registration, type_id: IdentifierScheme::FRENCH, language: 'FR')
  end

  # OOTS-France declares itself as a second agent on every request it relays.
  # It has no SIRET of its own, hence the fallback scheme.
  def self.intermediary_platform
    new(
      id: 'OOTSFRANCE',
      name: 'OOTS-France Intermediary Platform',
      type_id: IdentifierScheme::FRENCH_FALLBACK,
      language: 'EN',
    )
  end

  def ebms_identity = EbmsIdentity.new(id:, type_id:)

  def procedure_registered?(code) = code.in?(procedure_codes)

  # Chapter 4.5.1 §2.6, `PossibilityForPreview`: « The flag is set by the ER,
  # when such an exemption is required for the execution of the specific
  # procedure. »
  def preview_exempted?(code) = procedure_registered?(code) && code.in?(preview_exemptions)
end
