# An evidence type, as the common services describe it: an identifier from the
# Semantic Repository, one title per language, and the formats it is distributed
# in.
class EvidenceType
  include ActiveModel::Model
  include ActiveModel::Attributes
  include StrictValidation
  include SemanticRepositoryAsset
  include Described

  PDF = 'application/pdf'.freeze

  attribute :id, :string
  # { 'FR' => 'Justificatif de test', 'EN' => 'Test evidence' }
  attr_reader :descriptions, :details

  # The formats it is distributed in. A requested type names at least one:
  # `R-EDM-REQ-C032` (FATAL) asks for `sdg:DistributedAs` « at least once », and
  # chapter 4.5.1 §3.5 names what a second one is for: « an additional
  # sdg:DistributedAs element may be used to request a human-readable format
  # (e.g. JPEG, PNG, SVG, or PDF) for the same sdg:DataServiceEvidenceType ».
  # An announced type may name none: chapter 3.2.4 gives
  # `StructuredEvidenceTypeDistribution` `0..n`, for an OOTS data model alone,
  # and `R-EB-SUB-C048` (FATAL) keeps the PDF out of it. Outside the attribute
  # API for want of an `ActiveModel` `Array` type, as `descriptions` and
  # `details` are.
  #
  # Unvalidated for that reason: only an announced type is ever validated —
  # `validate!` is called on the Evidence Broker's answer alone. A requested
  # one carries its own refusal, in the parser, which is the only place that
  # can name `R-EDM-REQ-C032` in the `detail` the correspondent receives.
  attr_reader :distribution_formats

  validates :id, presence: true

  def initialize(attributes = {})
    @descriptions = attributes.delete(:descriptions) || {}
    @details = attributes.delete(:details) || {}
    @distribution_formats = attributes.delete(:distribution_formats) || []
    super
  end

  # Any of them: a request may name several distributions.
  def requests?(format) = distribution_formats.include?(format)
end
