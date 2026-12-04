module Directories
  # The formats one country distributes its evidence types in, as the Data
  # Service Directory alone says them (chapter 3.1.3 §3.2, chapter 3.1.4
  # §4.3.2.1). The Evidence Broker carries a format only for a type that has an
  # OOTS data model (`R-EB-SUB-C048`, `R-EB-SUB-C049`), so reading it there
  # would leave most types with none.
  #
  # One query per type, asked as the request path asks it — in the country that
  # publishes the type — and so read from the same cache.
  class DistributionFormats
    def initialize(country:, data_service_directory:)
      @data_service_directory = data_service_directory
      @country = country
      @services = {}
    end

    # By classification, the formats of every distribution its services
    # publish, each once.
    def of(evidence_types)
      evidence_types.map(&:id).uniq.index_with { |classification| distributed_as(classification) }
    end

    # How many data services publish one type, once `of` has read it.
    def services_count(classification) = @services.fetch(classification, []).size

    # What the query for one type names, for the reader of the page.
    def parameters(classification) = { 'evidence-type-classification' => classification, 'country-code' => @country }

    private

    # No service published, or a question to answer before the directory names
    # one: either way the type has no format to show. Any other refusal is the
    # page's, as a sweep of the catalogue raises its own.
    def distributed_as(classification)
      @services[classification] = @data_service_directory.data_services(evidence_type_classification: classification, country_code: @country)
      @services[classification].flat_map(&:distribution_formats).uniq
    rescue CommonServicesError => e
      raise unless e.nothing_published? || e.code == ProviderClassificationRequired::CODE

      []
    end
  end
end
