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
  attribute :public_hosts_only, :boolean, default: false
  # The key set a requester carries itself, the document an address would
  # serve, read at none: the test requester's (`TestRequester`). Nil for a
  # registered one.
  attribute :key_set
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
