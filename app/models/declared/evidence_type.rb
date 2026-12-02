module Declared
  class EvidenceType < ApplicationRecord
    include Record

    has_one :data_service, class_name: 'Declared::DataService', dependent: nil
    has_and_belongs_to_many :evidence_type_lists, class_name: 'Declared::EvidenceTypeList', join_table: 'declared_evidence_type_lists_evidence_types' # rubocop:disable Rails/HasAndBelongsToMany

    # Out of the declaration with its data service.
    def withdraw!
      data_service&.destroy!
      destroy!
    end

    def label = Worded.pick(titles) || classification.split('/').last
  end
end
