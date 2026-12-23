# Validated on demand rather than on reading: a request writes this into its
# `Requirements` slot and must refuse an identifier the rules would reject,
# where a catalogue entry the console can only display half of is still worth
# displaying.
class Requirement
  include ActiveModel::Model
  include ActiveModel::Attributes
  include StrictValidation
  include SemanticRepositoryAsset
  include Described

  # R-EDM-REQ-C008: a Semantic Repository URL ending in a UUID, the optional
  # midfix naming the environment — `sr.acc` on acceptance, `sr` in production.
  # Lower-case hexadecimal, that rule carrying no `i` flag.
  #
  # Every dot escaped, which the rule's own assertion does not do outside its
  # optional group: strict on what France emits.
  # `RequirementConformance::REQUIREMENT_IDENTIFIER` copies the assertion as
  # written for what France accepts; tightening it to this one would refuse
  # what a FATAL rule admits.
  IDENTIFIER = %r{\Ahttps://sr(\.[a-zA-Z]+)?\.oots\.tech\.ec\.europa\.eu/requirements/
                  [a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\z}x

  SMOKE_TESTS = %w[00000000-0000-0000-0000-000000000000 ffffffff-ffff-ffff-ffff-ffffffffffff].freeze

  attribute :id, :string

  attr_reader :descriptions, :details, :reference_frameworks

  validates :id, format: { with: IDENTIFIER, message: :format }
  # R-EDM-REQ-C010 and C094 make `lang` mandatory on the `sdg:Name` and the
  # `sdg:Description` a request carries; a wording the directory published
  # without one reaches `by_language` under a nil key, and would go out as
  # `lang=""`, which both rules refuse as fatal.
  validate :wordings_name_their_language

  def initialize(attributes = {})
    @descriptions = attributes.delete(:descriptions) || {}
    @details = attributes.delete(:details) || {}
    @reference_frameworks = attributes.delete(:reference_frameworks) || []
    super

    @reference_frameworks.each { |framework| framework.requirement = self }
  end

  def with_declarations(reference_frameworks) = self.class.new(id:, descriptions:, details:, reference_frameworks:)

  def detail = in_preferred_language(details)

  def detail_language = chosen_language_in(details)

  # The production Evidence Broker carries two requirements for smoke tests —
  # « Member States may assign their own Evidence Types to this Requirement to
  # perform Smoke Tests in the production system » —, under the nil and the max
  # UUID of RFC 9562, which no requirement of the Semantic Repository draws.
  def smoke_test? = uuid.in?(SMOKE_TESTS)

  def procedure_codes = reference_frameworks.filter_map { |declared| declared.procedure_code.presence }.uniq

  def countries = reference_frameworks.filter_map { |declared| declared.country.presence }.uniq

  private

  def wordings_name_their_language
    return if descriptions.keys.all?(&:present?) && details.keys.all?(&:present?)

    errors.add(:base, :unlabelled_wording)
  end
end
