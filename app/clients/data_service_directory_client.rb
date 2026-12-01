# The Data Service Directory: who, in a country, holds an evidence type, and
# at which access point (chapter 3.1.4).
#
# No `specification` parameter, and that is what lets France pick a version per
# correspondent: chapter 3.1.4 § 4.2.2 has a query omitting it come back with
# every Data Service using an OOTS EDM specification, whatever its version, and
# the `sdg:ConformsTo` each answer carries is then what decides.
class DataServiceDirectoryClient
  DATA_SERVICES_QUERY =
    'urn:fdc:oots:dsd:ebxml-regrep:queries:dataservices-by-evidencetype-and-jurisdiction'.freeze

  def initialize(query: nil)
    @query = query || CommonServicesQuery.new(CommonServicesInstance::DATA_SERVICE_DIRECTORY)
  end

  def interface(country_code: nil) = @query.answered_under('country-code' => country_code)

  # Everything the directory publishes about the pairing: what a request adopts
  # into its `DataServiceEvidenceType`, the organisations delivering it, and the
  # level of assurance no message carries but an operator reads.
  #
  # `classifications` answers a `DSD:ERR:0005`, by the UUID of each question —
  # chapter 3.1.4 §4.4.3.3: « MUST add a new query parameter for every
  # EvidenceProviderClassification element. The name of each parameter is the
  # identifier of the sdg:EvidenceProviderClassification/sdg:Identifier and the
  # value is the answer provided by the user ». The query is otherwise the
  # same, which the same chapter requires of it.
  #
  # `parser` reads the same answer another way, as `EvidenceBrokerClient` does.
  def data_services(evidence_type_classification:, country_code:, classifications: {}, parser: DataServicesResponseParser)
    read(evidence_type_classification:, country_code:, classifications:, parser:).data_services
  end

  private

  def read(evidence_type_classification:, country_code:, classifications:, parser:)
    @query.search(
      {
        queryId: DATA_SERVICES_QUERY,
        'evidence-type-classification': evidence_type_classification,
        'country-code': country_code,
        **classifications.to_h.transform_keys(&:to_sym),
      },
      parser:,
    )
  end
end
