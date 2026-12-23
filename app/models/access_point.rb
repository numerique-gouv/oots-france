# An eDelivery access point, C2 or C3 depending on which way the message
# travels. The EDM versions it declares in `conforms_to` decide the version
# every message of the exchange is written in.
class AccessPoint
  include ActiveModel::Model
  include ActiveModel::Attributes
  include StrictValidation
  include Described

  # Fixed by the TDD, and the same on every party of every message.
  ROLE = 'http://sdg.europa.eu/edelivery/gateway'.freeze

  # Chapter 4.7 §6 lists « Party ID and ID type of the Access Point » among the
  # parameters « specific to each Access Point deployment », and §2.1 admits
  # « the unregistered option urn:oasis:names:tc:ebcore:partyid-type:unregistered:[Code] »:
  # a constant a commit changes, no French deployment declaring another.
  SCHEME = 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR'.freeze

  attribute :id, :string
  attribute :type_id, :string

  attr_reader :descriptions, :conforms_to

  validates :id, :type_id, presence: true

  def initialize(attributes = {})
    @descriptions = attributes.delete(:descriptions) || {}
    @conforms_to = attributes.delete(:conforms_to) || []
    super
  end

  # Chapter 4.5.1 §2.2 has the `SpecificationIdentifier` agree with the
  # `ConformsTo` of the Access Service the requester chose, and nothing beyond
  # that ranks the versions a gateway offers: `EdmSpecification::SPOKEN` carries
  # the order.
  def specification(requested = nil)
    candidates = requested ? [requested] : EdmSpecification::SPOKEN

    candidates.find { |candidate| speaks?(candidate) }
  end

  # A silent access point speaks whatever is asked of it. Chapter 3.1.4 gives
  # `sdg:ConformsTo` a cardinality of 1..n, so an empty list is a directory
  # saying nothing rather than one saying no, and dropping a correspondent on
  # the strength of an omission would answer a directory's fault with ours.
  def speaks?(specification) = conforms_to.empty? || conforms_to.include?(specification.identifier)

  def self.sender = new(id: Settings.domibus_sender_id, type_id: SCHEME)
end
