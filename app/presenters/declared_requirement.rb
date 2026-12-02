# What France has declared for one European requirement, as the pages of the
# declaration show it: the evidence types meeting it alone, the combinations
# of several, `NoMatch`, the French procedures resting on it — each
# combination an alternative (chapter 3.2.5 §5.3, « combined via the logic
# operator 'OR' »).
#
# `published` says whether the Evidence Broker publishes it: true, false, or
# nil when its catalogue could not be read.
class DeclaredRequirement
  attr_reader :identifier, :names, :descriptions, :record, :published

  # The catalogue's requirements, then those only the declaration holds; the
  # declared ones first, each group in the order of its names.
  def self.listing(catalogue, records)
    declared = records.index_by(&:identifier)
    published = Array(catalogue).map { |requirement| new(requirement, record: declared.delete(requirement.identifier), published: true) }
    held = declared.values.map { |record| new(record, record:, published: catalogue ? false : nil) }

    sorted(published + held)
  end

  def self.sorted(requirements) = requirements.sort_by { |shown| [shown.declared? ? 0 : 1, shown.label.to_s.downcase] }

  def self.records = Declared::Requirement.includes(evidence_type_lists: { evidence_types: :data_service }, reference_frameworks: []).to_a

  def initialize(requirement, record:, published:)
    @identifier = requirement.identifier
    @names = requirement.names
    @descriptions = requirement.descriptions
    @record = record
    @published = published
  end

  def uuid = identifier.split('/').last

  def label = Declared::Worded.pick(names) || uuid

  def description = Declared::Worded.pick(descriptions)

  def lists = record&.evidence_type_lists.to_a

  def singles = lists.select(&:single?).map { |list| list.evidence_types.first }

  # The combinations where this evidence type meets the requirement alone.
  def lists_alone(evidence_type) = lists.select { |list| list.single? && list.evidence_types.include?(evidence_type) }

  def compounds = lists.select(&:compound?)

  def no_match? = lists.any?(&:no_match?)

  def answered? = singles.any? || compounds.any?

  def declared? = lists.any? || procedures.any?

  def procedures = record&.reference_frameworks.to_a

  # The filter of the listing: where France declared something, and where not.
  def state = lists.any? ? 'declared' : 'undeclared'

  def unpublished? = published == false
end
