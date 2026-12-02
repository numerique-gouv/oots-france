module Declared
  class ReferenceFramework < ApplicationRecord
    include Record

    has_and_belongs_to_many :requirements, class_name: 'Declared::Requirement', join_table: 'declared_reference_frameworks_requirements' # rubocop:disable Rails/HasAndBelongsToMany

    def label = Worded.pick(titles) || identifier

    def self.for_declaration = super.includes(:requirements)

    def self.linked(entry, written) = { requirements: entry.requirements.map { |key| written[:requirements].fetch(key) } }

    private

    def links = { requirements: requirements.map(&:identifier) }
  end
end
