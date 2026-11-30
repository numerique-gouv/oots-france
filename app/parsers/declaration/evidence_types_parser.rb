class Declaration
  # The combinations and the evidence types meeting one requirement, as the
  # Evidence Broker answers its evidence types query (chapter 3.2.4). The
  # procedures it carries around them are those of every country, the query
  # filtering the lists alone, and are not read; nor are the lists of another
  # country, should the answer carry any.
  class EvidenceTypesParser < ResponseParser
    def evidence_type_lists = @read

    attr_reader :requirement, :evidence_types

    private

    # The query names one requirement, and the answer carries it alone.
    def read
      found = the_requirement
      return [] if found.nil?

      @requirement = read_requirement(found)
      reject_unheld(found, owner: requirement.identifier, ignored: %w[ReferenceFramework])

      lists = french(all(found, './sdg:EvidenceTypeList'))
      @evidence_types = lists.flat_map { |list| all(list, './sdg:EvidenceType').map { |type| read_type(type) } }
      lists.map { |list| read_list(list) }
    end

    def the_requirement
      requirements = records(REQUIREMENT)
      raise CommonServicesError, I18n.t('parsers.declaration.evidence_types.several', count: requirements.size) if requirements.many?

      requirements.first
    end

    def read_list(found)
      identifier = required(text(found, './sdg:Identifier'), 'Identifier', owner: 'sdg:EvidenceTypeList')

      EvidenceTypeList.new(
        identifier:,
        names: wordings(found, 'Name'),
        match_type: text(found, './sdg:MatchType').presence,
        match_descriptions: wordings(found, 'MatchDescription'),
        country: country(found),
        requirement: requirement.identifier,
        evidence_types: texts(found, 'EvidenceType/sdg:EvidenceTypeClassification'),
      )
    end

    def read_type(found)
      classification = required(text(found, './sdg:EvidenceTypeClassification'), 'EvidenceTypeClassification', owner: 'sdg:EvidenceType')

      EvidenceType.new(
        classification:,
        titles: wordings(found, 'Title'),
        descriptions: wordings(found, 'Description'),
        distributions: all(found, './sdg:StructuredEvidenceTypeDistribution').map { |distribution| read_distribution(distribution, classification) },
      )
    end

    def read_distribution(found, classification)
      { 'format' => required(text(found, './sdg:Format'), 'Format', owner: classification), 'conforms_to' => text(found, './sdg:ConformsTo').presence }
    end
  end
end
