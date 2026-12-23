module Directories
  # The formats one country distributes its evidence types in, as the Data
  # Service Directory alone says them (chapter 3.1.3 §3.2, chapter 3.1.4
  # §4.3.2.1). The Evidence Broker carries a format only for a type that has an
  # OOTS data model (`R-EB-SUB-C048`, `R-EB-SUB-C049`), so reading it there
  # would leave most types with none.
  class DistributionFormats
    def initialize(country:, data_service_directory:)
      @data_service_directory = data_service_directory
      @country = country
      @services = {}
    end

    def of(evidence_types)
      evidence_types.map(&:id).uniq.index_with { |classification| distributed_as(classification) }
    end

    def services_count(classification) = @services.fetch(classification, []).size

    def parameters(classification) = { 'evidence-type-classification' => classification, 'country-code' => @country }

    private

    def distributed_as(classification)
      @services[classification] = @data_service_directory.data_services(evidence_type_classification: classification, country_code: @country)
      @services[classification].flat_map(&:distribution_formats).uniq
    rescue CommonServicesError => e
      raise unless e.nothing_published? || e.code == ProviderClassificationRequired::CODE

      []
    end
  end
end
