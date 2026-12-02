require 'rails_helper'

RSpec.describe SubmitObjectsRequestBuilder do
  subject(:document) { Nokogiri::XML(described_class.new(declaration:, uuid: Oots::SequentialUuids.new).render) }

  let(:declaration) { Oots::DeclarationSpecimen.new.declaration }
  let(:namespaces) { OotsNamespaces::NAMESPACES.merge('lcm' => 'urn:oasis:names:tc:ebxml-regrep:xsd:lcm:4.0') }

  def classified(node) = document.xpath("//rim:RegistryObject[rim:Classification/@classificationNode='#{node}']", namespaces)

  def associations(type)
    document.xpath("//rim:RegistryObject[@type='urn:oasis:names:tc:ebxml-regrep:AssociationType:#{type}']", namespaces)
  end

  it 'is one combined submission carrying every object of the declaration, and no classification scheme' do
    expect(document.root.name).to eq('SubmitObjectsRequest')
    expect(document.root['checkReferences']).to eq('true')
    expect(%w[ReferenceFramework Requirement EvidenceTypeList EvidenceType EvidenceProvider AccessService DataServiceEvidenceType]
      .index_with { classified(it).size }).to eq(
        'ReferenceFramework' => 2, 'Requirement' => 2, 'EvidenceTypeList' => 2, 'EvidenceType' => 2,
        'EvidenceProvider' => 1, 'AccessService' => 1, 'DataServiceEvidenceType' => 2,
      )
    expect(document.xpath("//rim:Slot[@name='ClassificationScheme']", namespaces)).to be_empty
  end

  it 'gives each object an urn:uuid of its own, which every association names' do
    ids = document.xpath('//rim:RegistryObject[rim:Classification]', namespaces).pluck('id')
    ends = document.xpath("//rim:RegistryObject[@xsi:type='rim:AssociationType']", namespaces)
      .flat_map { [it['sourceObject'], it['targetObject']] }

    expect(ids).to all(match(/\Aurn:uuid:\h{8}-\h{4}-4\h{3}-\h{4}-\h{12}\z/))
    expect(ids.uniq.size).to eq(ids.size)
    expect(ends - ids).to be_empty
  end

  it 'draws the identifiers anew at each rendering, the request\'s first' do
    first, second = Array.new(2) { described_class.new(declaration:) }

    expect(Nokogiri::XML(first.render).root['id']).to eq(first.request_id)
    expect(first.request_id).not_to eq(second.request_id)
    expect(first.id(:requirements, declaration.requirements.first.key))
      .not_to eq(second.id(:requirements, declaration.requirements.first.key))
  end

  it 'carries the requirement a combination meets, which its FulfillsRequirement targets' do
    test_requirement = classified('Requirement').find do |found|
      found.at_xpath('.//sdg:Identifier', namespaces).text == Oots::DeclarationSpecimen::TEST_REQUIREMENT
    end

    expect(associations('FulfillsRequirement').pluck('targetObject')).to include(test_requirement['id'])
  end

  it 'links each type to its combinations, each requirement to its procedures, each data service to its provider' do
    expect(associations('ContainsEvidence').size).to eq(3)
    expect(associations('DerivesFromReferenceFramework').size).to eq(2)
    expect(associations('ProvidesEvidenceType').size).to eq(2)
  end

  it 'points each association from the object the TDD name as its source to its target' do
    kinds = %w[EvidenceTypeList EvidenceType Requirement ReferenceFramework EvidenceProvider AccessService DataServiceEvidenceType]
      .flat_map { |node| classified(node).map { [it['id'], node] } }.to_h

    ends = %w[ContainsEvidence FulfillsRequirement DerivesFromReferenceFramework UsesAccessService ProvidesEvidenceType].index_with do |type|
      associations(type).map { [kinds[it['sourceObject']], kinds[it['targetObject']]] }.uniq
    end

    expect(ends).to eq(
      'ContainsEvidence' => [%w[EvidenceTypeList EvidenceType]], 'FulfillsRequirement' => [%w[EvidenceTypeList Requirement]],
      'DerivesFromReferenceFramework' => [%w[Requirement ReferenceFramework]], 'UsesAccessService' => [%w[EvidenceProvider AccessService]],
      'ProvidesEvidenceType' => [%w[EvidenceProvider DataServiceEvidenceType]],
    )
  end

  it 'writes no optional element the declaration leaves empty' do
    bare = declaration.with(
      data_services: declaration.data_services.map { it.with(level_of_assurance: nil, notes: {}, distributions: [{ 'format' => 'application/pdf', 'languages' => [], 'conforms_to' => nil }]) },
      reference_frameworks: declaration.reference_frameworks.map { it.with(procedure_code: nil, country: nil) },
    )
    rendered = Nokogiri::XML(described_class.new(declaration: bare).render)

    %w[AuthenticationLevelOfAssurance Note DistributedAs/sdg:ConformsTo DistributedAs/sdg:Language RelatedTo ReferenceFramework/sdg:Jurisdiction].each do |path|
      expect(rendered.xpath("//sdg:#{path}", namespaces)).to be_empty, path
    end
  end

  it 'links the access point to the provider once, however many data services they share' do
    expect(associations('UsesAccessService').size).to eq(1)
  end

  it 'carries what a data service publishes, element by element' do
    service = classified('DataServiceEvidenceType').first.at_xpath('.//sdg:DataServiceEvidenceType', namespaces)

    expect(service.xpath('sdg:DistributedAs/sdg:Format', namespaces).map(&:text)).to eq(%w[application/json application/pdf])
    expect(service.xpath('sdg:DistributedAs[sdg:Format="application/pdf"]/sdg:Language', namespaces).map(&:text)).to eq(%w[FR])
    expect(service.at_xpath('sdg:AuthenticationLevelOfAssurance', namespaces).text).to eq('Substantial')
    expect(service.at_xpath('sdg:Note[@lang="FR"]', namespaces).text).to eq('Gratuit')
  end

  it 'writes the address lines in the order of the SDG schema' do
    expect(classified('EvidenceProvider').sole.xpath('.//sdg:Address/*', namespaces).map(&:name))
      .to eq(%w[PostCode PostCityName AdminUnitLevel1])
  end

  it 'escapes what it interpolates' do
    expect(document.errors).to be_empty
    expect(document.at_xpath("//sdg:ReferenceFramework/sdg:Description[@lang='FR']", namespaces).text)
      .to eq('Demande de bourse & suivi')
  end

  it 'refuses to link to an object the declaration does not hold' do
    without = declaration.with(requirements: declaration.requirements.first(1))

    expect { described_class.new(declaration: without).render }.to raise_error(KeyError)
  end
end
