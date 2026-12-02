module Declared
  class EvidenceTypeList < ApplicationRecord
    include Record

    NO_MATCH = 'NoMatch'.freeze

    belongs_to :requirement, class_name: 'Declared::Requirement'
    has_and_belongs_to_many :evidence_types, class_name: 'Declared::EvidenceType', join_table: 'declared_evidence_type_lists_evidence_types' # rubocop:disable Rails/HasAndBelongsToMany

    scope :no_match, -> { where(match_type: NO_MATCH) }

    def self.for_declaration = super.includes(:requirement, :evidence_types)

    def self.linked(entry, written)
      {
        requirement: written[:requirements].fetch(entry.requirement),
        evidence_types: entry.evidence_types.map { |key| written[:evidence_types].fetch(key) },
      }
    end

    def no_match? = match_type == NO_MATCH

    def label = Worded.pick(names) || evidence_types.map(&:label).join(' + ')

    def single? = !no_match? && evidence_types.size == 1

    def compound? = evidence_types.size > 1

    private

    def links = { requirement: requirement.identifier, evidence_types: evidence_types.map(&:classification) }
  end
end
