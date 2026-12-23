# Chapter 3.2.4: the country of the requirements query is the requester's
# jurisdiction, that of the evidence types query the provider's.
class EvidenceBrokerClient
  REQUIREMENTS_QUERY =
    'urn:fdc:oots:eb:ebxml-regrep:queries:requirements-by-procedure-and-jurisdiction'.freeze
  EVIDENCE_TYPES_QUERY =
    'urn:fdc:oots:eb:ebxml-regrep:queries:evidence-types-by-requirement-and-jurisdiction'.freeze

  def initialize(query: nil)
    @query = query || CommonServicesQuery.new(CommonServicesInstance::EVIDENCE_BROKER)
  end

  def interface(country_code: nil) = @query.answered_under('country-code' => country_code)

  # Both parameters of that query are optional, and dropped rather than sent
  # empty: asked with neither, the directory answers everything it holds, which
  # is what a listing wants and what a request never asks for.
  def requirements(procedure_code: nil, country_code: nil, parser: RequirementsResponseParser)
    @query.search(
      { queryId: REQUIREMENTS_QUERY, 'procedure-id': procedure_code, 'country-code': country_code }.compact_blank,
      parser:,
    ).requirements
  end

  def evidence_types(requirement_id:, country_code:) = requirement_evidence(requirement_id:, country_code:).evidence_types

  # Chapter 3.2.4 §4.3.1 has this answer carry the requirement it is about
  # whole. Without a country, the requirement as the catalogue publishes it,
  # whoever declares it.
  def requirement_evidence(requirement_id:, country_code:, parser: EvidenceTypesResponseParser)
    @query.search(
      { queryId: EVIDENCE_TYPES_QUERY, 'requirement-id': requirement_id, 'country-code': country_code }.compact,
      parser:,
    )
  end

  def evidence_type_lists(requirement_id:, country_code: nil)
    @query.search(
      { queryId: EVIDENCE_TYPES_QUERY, 'requirement-id': requirement_id, 'country-code': country_code }.compact_blank,
      parser: EvidenceTypesResponseParser,
    ).evidence_type_lists
  end
end
