require 'rails_helper'

# A submission replaces everything France publishes (chapter 3.6.3 §3.1): what
# the directories publish must come back, value for value, in the submission
# rendered from the base they initialised. Both sides are walked as bare XML,
# never through `Declaration::ResponseParser`, so that a blind spot of the
# reader cannot hide on both sides at once.
RSpec.describe 'A declaration read from the directories, kept, then submitted' do
  let(:requirement_id) { FrenchDeclarationAnswers::REQUIREMENT }
  let(:other_requirement_id) { FrenchDeclarationAnswers::OTHER_REQUIREMENT }
  let(:status) { FrenchDeclarationAnswers::STUDENT_STATUS }
  let(:attestation) { FrenchDeclarationAnswers::ATTESTATION }

  let(:answers) do
    {
      {} => answer('Requirement', requirement(requirement_id), requirement(other_requirement_id)),
      { 'country-code' => 'FR' } => answer('Requirement', requirement(requirement_id, framework(1), framework(2)),
        requirement(other_requirement_id, framework(1))),
      { 'requirement-id' => requirement_id, 'country-code' => 'FR' } => answer('Requirement', requirement(requirement_id, combination, no_match)),
      { 'requirement-id' => other_requirement_id, 'country-code' => 'FR' } => refusal('EB:ERR:0001'),
      { 'evidence-type-classification' => status, 'country-code' => 'FR' } => answer('DataServiceEvidenceType', status_service),
      { 'evidence-type-classification' => attestation, 'country-code' => 'FR' } => answer('DataServiceEvidenceType', attestation_service),
    }
  end

  let(:documents) { answers.values.map { Nokogiri::XML(it) } }

  let(:message) do
    french_directories(answers).read.persist!
    Nokogiri::XML(SubmitObjectsRequestBuilder.new(declaration: Declaration.load).render)
  end

  let(:namespaces) { OotsNamespaces::NAMESPACES }

  # Every text and attribute a directory chose carries what `escape` must
  # handle, so that a value rendered unescaped breaks the comparison.
  def odd(text) = "#{text} &amp; &lt;x&gt; &quot;y&quot;"

  def requirement(identifier, *inside)
    "<sdg:Requirement><sdg:Identifier>#{identifier}</sdg:Identifier>" \
      "<sdg:Name lang=\"EN\">#{odd('Proof of enrolment')}</sdg:Name><sdg:Name lang=\"FR\">#{odd('Inscription')}</sdg:Name>" \
      "<sdg:Description lang=\"EN\">#{odd('Enrolled')}</sdg:Description><sdg:Description lang=\"FR\">#{odd('Inscrit')}</sdg:Description>" \
      "#{inside.join}</sdg:Requirement>"
  end

  def framework(number)
    "<sdg:ReferenceFramework><sdg:Identifier>#{number}1111111-0000-4000-8000-000000000001</sdg:Identifier>" \
      "<sdg:Title lang=\"FR\">#{odd("Démarche #{number}")}</sdg:Title><sdg:Title lang=\"EN\">#{odd("Procedure #{number}")}</sdg:Title>" \
      "<sdg:Description lang=\"FR\">#{odd('Une démarche')}</sdg:Description><sdg:Description lang=\"EN\">#{odd('A procedure')}</sdg:Description>" \
      "<sdg:RelatedTo><sdg:Identifier>#{odd("T#{number}")}</sdg:Identifier></sdg:RelatedTo>" \
      '<sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Jurisdiction></sdg:ReferenceFramework>'
  end

  def combination
    '<sdg:EvidenceTypeList><sdg:Identifier>eeeeeeee-0000-4000-8000-000000000005</sdg:Identifier>' \
      "<sdg:Name lang=\"FR\">#{odd('Statut et attestation')}</sdg:Name><sdg:Name lang=\"EN\">#{odd('Status and attestation')}</sdg:Name>" \
      "#{status_type}#{attestation_type}" \
      '<sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Jurisdiction></sdg:EvidenceTypeList>'
  end

  def no_match
    '<sdg:EvidenceTypeList><sdg:Identifier>eeeeeeee-0000-4000-8000-000000000006</sdg:Identifier>' \
      "<sdg:Name lang=\"FR\">#{odd('Rien')}</sdg:Name><sdg:MatchType>NoMatch</sdg:MatchType>" \
      "<sdg:MatchDescription lang=\"FR\">#{odd('Aucun')}</sdg:MatchDescription><sdg:MatchDescription lang=\"EN\">#{odd('None')}</sdg:MatchDescription>" \
      '<sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Jurisdiction></sdg:EvidenceTypeList>'
  end

  # Two distributions, each with its own data model: one bound to the other's
  # format would keep every value and break the pair the rules judge.
  def status_type
    "<sdg:EvidenceType><sdg:EvidenceTypeClassification>#{status}</sdg:EvidenceTypeClassification>" \
      "<sdg:Title lang=\"FR\">#{odd('Statut étudiant')}</sdg:Title><sdg:Title lang=\"EN\">#{odd('Student status')}</sdg:Title>" \
      "<sdg:Description lang=\"FR\">#{odd('Le statut')}</sdg:Description><sdg:Description lang=\"EN\">#{odd('The status')}</sdg:Description>" \
      "#{structured('application/json', odd('https://sr.oots.tech.ec.europa.eu/datamodels/json'))}" \
      "#{structured('application/xml', odd('https://sr.oots.tech.ec.europa.eu/datamodels/xml'))}</sdg:EvidenceType>"
  end

  def attestation_type
    "<sdg:EvidenceType><sdg:EvidenceTypeClassification>#{attestation}</sdg:EvidenceTypeClassification>" \
      "<sdg:Title lang=\"FR\">#{odd('Attestation')}</sdg:Title>" \
      '<sdg:StructuredEvidenceTypeDistribution><sdg:Format>application/xml</sdg:Format></sdg:StructuredEvidenceTypeDistribution></sdg:EvidenceType>'
  end

  def status_service
    "<sdg:DataServiceEvidenceType><sdg:Identifier>#{odd('ffffffff-0000-4000-8000-000000000006')}</sdg:Identifier>" \
      "<sdg:EvidenceTypeClassification>#{status}</sdg:EvidenceTypeClassification>" \
      "<sdg:Title lang=\"FR\">#{odd('Statut (MESRI)')}</sdg:Title><sdg:Title lang=\"EN\">#{odd('Status (MESRI)')}</sdg:Title>" \
      "<sdg:Description lang=\"FR\">#{odd('Le service')}</sdg:Description><sdg:Description lang=\"EN\">#{odd('The service')}</sdg:Description>" \
      '<sdg:DistributedAs><sdg:Format>application/json</sdg:Format><sdg:Language>FR</sdg:Language><sdg:Language>EN</sdg:Language>' \
      "<sdg:ConformsTo>#{odd('https://sr.oots.tech.ec.europa.eu/datamodels/json')}</sdg:ConformsTo></sdg:DistributedAs>" \
      '<sdg:DistributedAs><sdg:Format>application/pdf</sdg:Format><sdg:Language>DE</sdg:Language></sdg:DistributedAs>' \
      "#{access_service('AP_FR_01', '13002526500013')}<sdg:AuthenticationLevelOfAssurance>High</sdg:AuthenticationLevelOfAssurance>" \
      "<sdg:Note lang=\"FR\">#{odd('Une note')}</sdg:Note><sdg:Note lang=\"EN\">#{odd('A note')}</sdg:Note></sdg:DataServiceEvidenceType>"
  end

  def attestation_service
    "<sdg:DataServiceEvidenceType><sdg:Identifier>#{odd('ffffffff-0000-4000-8000-000000000007')}</sdg:Identifier>" \
      "<sdg:EvidenceTypeClassification>#{attestation}</sdg:EvidenceTypeClassification>" \
      "<sdg:Title lang=\"FR\">#{odd('Attestation')}</sdg:Title>" \
      "<sdg:DistributedAs><sdg:Format>application/xml</sdg:Format></sdg:DistributedAs>#{access_service('AP_FR_02', '13002526500021')}" \
      '</sdg:DataServiceEvidenceType>'
  end

  def access_service(identifier, provider)
    "<sdg:AccessService><sdg:Identifier schemeID=\"#{odd('urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR')}\">#{odd(identifier)}</sdg:Identifier>" \
      "<sdg:Name lang=\"EN\">#{odd('Access point')}</sdg:Name><sdg:Name lang=\"FR\">#{odd('Point d\'accès')}</sdg:Name>" \
      "<sdg:ConformsTo>#{odd('oots-edm:v1.2')}</sdg:ConformsTo><sdg:ConformsTo>#{odd('oots-edm:v2.0')}</sdg:ConformsTo>" \
      "<sdg:Publisher><sdg:Identifier schemeID=\"#{odd('urn:cef.eu:names:identifier:EAS:0009')}\">#{odd(provider)}</sdg:Identifier>" \
      "<sdg:Name lang=\"FR\">#{odd("Ministère #{provider}")}</sdg:Name><sdg:Name lang=\"EN\">#{odd("Ministry #{provider}")}</sdg:Name>" \
      "<sdg:Address>#{address}</sdg:Address>" \
      '<sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Jurisdiction></sdg:Publisher></sdg:AccessService>'
  end

  # Every line, in the order of `sdg:AddressType`, which the base's `jsonb`
  # would otherwise reorder by key length.
  def address = Declaration::EvidenceProvider::ADDRESS_LINES.map { |line| "<sdg:#{line}>#{odd(line)}</sdg:#{line}>" }.join

  # The objects of the two directories' model, each named by what names it
  # there: an identifier, with its scheme for a party, or a classification.
  def root?(node) = node.name.in?(%w[Requirement ReferenceFramework EvidenceTypeList EvidenceType DataServiceEvidenceType AccessService Publisher])

  def name_of(node)
    found = node.at_xpath('./sdg:Identifier | ./sdg:EvidenceTypeClassification', namespaces)
    [node.name, found.text.strip, *found['schemeID']]
  end

  # What an element says, its children kept with it — a distribution with its
  # own format and data model —, and an object nested in it left apart.
  def said(node)
    children = node.element_children.reject { root?(it) }.map { said(it) }.sort_by(&:inspect)
    [node.name, node.attribute_nodes.to_h { [it.name, it.value] }, children.empty? ? node.text.strip : children]
  end

  def objects(document) = document.xpath('//sdg:*', namespaces).select { root?(it) }.map { [name_of(it), said(it)] }

  def published_objects
    documents.flat_map { objects(it) }.each_with_object({}) do |(name, found), all|
      raise "#{name} published twice, differently" if all.key?(name) && all[name] != found

      all[name] = found
    end
  end

  def submitted_objects
    objects(message).each_with_object({}) do |(name, found), all|
      raise "#{name} submitted twice" if all.key?(name)

      all[name] = found
    end
  end

  it 'submits every object the directories publish, with every value it carries, once, and nothing else' do
    expect(submitted_objects).to eq(published_objects)
  end

  # Chapters 3.2.5 §5.3 and 3.1.6 §6.4 link in a submission what an answer
  # nests — but a data service's access point, which §6.4 links to the
  # provider instead: the provider provides the data service and uses the
  # access point.
  it 'links in the submission the objects the answers nest' do
    published = documents.flat_map { |document| document.xpath('//sdg:*', namespaces).select { root?(it) && root?(it.parent) && it.name != 'AccessService' } }
      .map { [name_of(it.parent), name_of(it)].to_set }
    published += documents.flat_map { |document| document.xpath('//sdg:DataServiceEvidenceType', namespaces) }
      .map { [name_of(it), name_of(it.at_xpath('./sdg:AccessService/sdg:Publisher', namespaces))].to_set }

    named = message.xpath('//rim:RegistryObject[rim:Slot]', namespaces).to_h { [it['id'], name_of(it.at_xpath('rim:Slot/rim:SlotValue/*', namespaces))] }
    submitted = message.xpath("//rim:RegistryObject[@xsi:type='rim:AssociationType']", namespaces)
      .map { [named.fetch(it['sourceObject']), named.fetch(it['targetObject'])].to_set }

    expect(submitted.size).to eq(submitted.uniq.size)
    expect(submitted.to_set).to eq(published.to_set)
  end

  it 'writes the address lines in the order of the SDG schema, whatever order the base keeps them in' do
    expect(message.xpath('//sdg:Publisher/sdg:Address', namespaces).map { it.element_children.map(&:name) })
      .to all(eq(Declaration::EvidenceProvider::ADDRESS_LINES))
  end

  # Without it, the answers above would prove the round trip on part of what
  # the reader holds only. A title under `RelatedTo` is the one exception: the
  # reader passes it by, R-LCM-SUB-S040 forbidding it in a submission.
  it 'publishes, in the answers above, every element the reader holds, and twice each it holds several of' do
    elements = documents.flat_map { |document| document.xpath('//sdg:*', namespaces).to_a }
    published = elements.map { [it.parent.name, it.name] }.uniq
    repeated = elements.flat_map { |parent| parent.element_children.map(&:name).tally.select { |_, count| count > 1 }.keys.map { [parent.name, it] } }.uniq
    held = Declaration::ResponseParser::HELD.flat_map { |parent, (children, _)| children.map { [parent, it] } }
    several = Declaration::ResponseParser::HELD.flat_map { |parent, (_, children)| children.map { [parent, it] } }

    expect(held - published).to eq([%w[RelatedTo Title]])
    expect(several - repeated).to eq([%w[RelatedTo Title]])
  end
end
