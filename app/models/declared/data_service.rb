module Declared
  class DataService < ApplicationRecord
    include Record

    belongs_to :evidence_type, class_name: 'Declared::EvidenceType'
    belongs_to :evidence_provider, class_name: 'Declared::EvidenceProvider'
    belongs_to :access_service, class_name: 'Declared::AccessService'

    def self.for_declaration = super.includes(:evidence_type, :evidence_provider, :access_service)

    def self.linked(entry, written)
      {
        evidence_type: written[:evidence_types].fetch(entry.evidence_type),
        evidence_provider: written[:evidence_providers].fetch(entry.evidence_provider),
        access_service: written[:access_services].fetch(entry.access_service),
      }
    end

    # One `sdg:DistributedAs` per format, in the order of `formats`. A format
    # already distributed keeps the languages and the data model the
    # directories published for it; a new one has neither, the console
    # offering no `ConformsTo`.
    def self.distributions_for(formats, kept: [])
      formats.map do |format|
        kept.find { |distribution| distribution['format'] == format } || { 'format' => format, 'languages' => [], 'conforms_to' => nil }
      end
    end

    def formats = distributions.pluck('format')

    private

    def links
      {
        evidence_type: evidence_type.classification,
        evidence_provider: [evidence_provider.scheme_id, evidence_provider.identifier],
        access_service: [access_service.scheme_id, access_service.identifier],
      }
    end
  end
end
