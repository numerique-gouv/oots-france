# The evidence types that satisfy a requirement, as the Evidence Broker
# returns them (chapter 3.2.4).
#
# The answer groups the types into `sdg:EvidenceTypeList`s: a list holds the
# types that together meet the requirement, and several lists are alternatives
# to one another. `EvidenceRequest::ResolveEvidenceType` reads them flattened,
# keeping the type its caller names and the first otherwise, and the console
# shows the grouping.
#
# `country-code` being optional on this query, the lists of every country come
# back at once — each naming its own jurisdiction.
class EvidenceTypesResponseParser < CommonServicesResponseParser
  include RequirementReading

  def evidence_types = @read

  def evidence_type_lists = @lists

  # The requirement the answer is about, which chapter 3.2.4 §4.3.1 has it carry
  # whole — identifier, names, descriptions — around its evidence type lists:
  # what a request naming a requirement it already knows writes into its
  # `Requirements` slot, with no first query to read it from. Read on demand,
  # the readers of the lists having no use for it.
  def requirement
    return @requirement if defined?(@requirement)

    declared = records(REQUIREMENT).first
    @requirement = declared && build_requirement(declared)
  end

  private

  # The flattened types are what `@read` holds, so that an answer whose lists
  # are all empty is still rejected as unreadable — unless one of them says its
  # emptiness is deliberate.
  def read
    @lists = records(REQUIREMENT).flat_map do |declared|
      all(declared, './sdg:EvidenceTypeList').map { |found| build_list(found) }
    end

    @lists.flat_map(&:evidence_types)
  end

  # An explicitly empty list is a reading, not a failure to read. Chapter 3.2.4
  # has a member state declare `NoMatch` to say it knows no evidence of its own
  # satisfies the requirement in that jurisdiction, where `EB:ERR:0001` means
  # the broker holds no information at all — « the Evidence Broker does not
  # construct NoMatch automatically ».
  def nothing_readable? = super && !declared_empty?

  # `R-EB-EVI-S015` bears on one list — it excuses a list without evidence types
  # only under `NoMatch` — so **every** empty list has to say so for the answer
  # to count as read. One that stays silent is an answer we failed to read even
  # beside a neighbour that declared itself, and `country-code` being optional
  # here, that neighbour is often another member state entirely.
  def declared_empty? = @lists.any? && @lists.all?(&:no_match?)

  def build_list(found)
    EvidenceTypeList.new(
      id: text(found, './sdg:Identifier'),
      country: list_country(found),
      descriptions: by_language(all(found, './sdg:Name')),
      match_type: text(found, './sdg:MatchType').presence,
      match_descriptions: by_language(all(found, './sdg:MatchDescription')),
      evidence_types: all(found, './sdg:EvidenceType').map { |type| build(type) },
    )
  end

  # The 1.2 line carries the jurisdiction on each `sdg:EvidenceType` and not on
  # the list, the reverse of 2.0 ([chapter 3.2.3 of
  # the TDD v1.2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/920061705)): a combination is then
  # the country's that all its types name, and none if they name several or
  # none.
  def list_country(found)
    return text(found, './sdg:Jurisdiction/sdg:AdminUnitLevel1').presence unless specification == CommonServicesSpecification::FALLBACK

    named = all(found, './sdg:EvidenceType').map { |type| text(type, './sdg:Jurisdiction/sdg:AdminUnitLevel1').presence }.uniq
    named.first if named.one?
  end

  # `StructuredEvidenceTypeDistribution` names the format only for a structured
  # evidence type; an unstructured one leaves `EvidenceType` to its default. One
  # entry at most either way — the several distributions an `EvidenceType` can
  # hold are what a *request* names, not what the Evidence Broker publishes.
  #
  # Validated here and not left to the message builder: an entry without its
  # classification would otherwise travel as far as the `EvidenceTypeClassification`
  # slot of an outgoing request, which the TDD make mandatory, and go out empty.
  def build(found)
    format = text(found, './sdg:StructuredEvidenceTypeDistribution/sdg:Format')

    EvidenceType.new(
      id: text(found, './sdg:EvidenceTypeClassification'),
      descriptions: by_language(all(found, './sdg:Title')),
      details: by_language(all(found, './sdg:Description')),
      **(format.present? ? { distribution_formats: [format] } : {}),
    ).validate!(:announced_evidence_type, error: CommonServicesError)
  end
end
