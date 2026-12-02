module Declared
  class Requirement < ApplicationRecord
    include Record

    has_many :evidence_type_lists, class_name: 'Declared::EvidenceTypeList', dependent: nil
    has_and_belongs_to_many :reference_frameworks, class_name: 'Declared::ReferenceFramework', join_table: 'declared_reference_frameworks_requirements' # rubocop:disable Rails/HasAndBelongsToMany

    # R-LCM-SUB-S073 (FATAL): a requirement is in the submission as the target
    # of a combination or of a procedure; one neither names would be published
    # for nothing, and the directories only read France's through them.
    scope :unnamed, -> { where.missing(:evidence_type_lists).where.not(id: joins(:reference_frameworks).select(:id)) }
  end
end
