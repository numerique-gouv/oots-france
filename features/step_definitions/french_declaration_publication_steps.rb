PROOF_OF_BIRTH = 'https://sr.acc.oots.tech.ec.europa.eu/requirements/df81cba1-1936-46fe-ad4b-53254b79bf55'.freeze

SDG = OotsNamespaces::NAMESPACES.slice('sdg').freeze

# The questions the publication asks the directories — `FrenchDeclaration#read`,
# and `#requirement` for the requirement added —, answered for a France whose
# declaration a submission accepts whole: no capture holds one, so the answers
# are written, and the signature doubled. Declared after those of the
# `Contexte`, these stubs win over them.
Étantdonné('une France qui publie aux annuaires une déclaration complète') do
  answers = FRENCH_DECLARATION_ANSWERS.french_answers
  stub_directory_resolution
  stub_directory_signature

  stub_directory_body('eb', 'evidence-types-by-requirement', FRENCH_DECLARATION_ANSWERS.answer('Requirement', catalogue_requirement(PROOF_OF_BIRTH)),
    requirement: PROOF_OF_BIRTH)
  stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_empty', country: 'FR')
  stub_directory_body('eb', 'evidence-types-by-requirement',
    answers.fetch({ 'requirement-id' => FrenchDeclarationAnswers::REQUIREMENT, 'country-code' => 'FR' }),
    requirement: FrenchDeclarationAnswers::REQUIREMENT, country: 'FR')
  stub_directory_body('eb', 'requirements-by-procedure', answers.fetch({ 'country-code' => 'FR' }), country: 'FR')
  [FrenchDeclarationAnswers::STUDENT_STATUS, FrenchDeclarationAnswers::ATTESTATION].each do |classification|
    stub_data_services(classification, answers.fetch({ 'evidence-type-classification' => classification, 'country-code' => 'FR' }))
  end
end

# The Data Service Directory, which only the job of publication asks here: what
# it was asked is written down in the order the gateway sees.
def stub_data_services(classification, body)
  stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search")
    .with(query: hash_including('queryId' => a_string_including('dataservices-by-evidencetype'),
      'evidence-type-classification' => classification, 'country-code' => 'FR'))
    .to_return do
      calls_in_order << :declaration_read
      { body:, headers: { 'content-type' => 'application/x-ebrs+xml' } }
    end
end

Étantdonné('une passerelle qui accepte les soumissions') do
  stub_lcm_gateway
end

# The job the browser queued on saving, which reads the declaration and hands
# the submission to the gateway.
Quand('les Common Services reçoivent la soumission de la France') do
  perform_queued(PublishRevisionJob)
  expect(submitted_request_ids.size).to eq(1), -> { "Rien n'est parti : #{LcmSubmission.last&.attributes.inspect}" }
end

# What the list reads again once the publication succeeded.
Quand('ils répondent par un succès') do
  stub_directory_body('eb', 'requirements-by-procedure', catalogue_publishing(@added_code, @added_title))
  answer_lcm_submission
end

Alors("les Common Services n'ont reçu qu'une soumission, partie après la lecture de la déclaration française") do
  expect(submitted_request_ids.size).to eq(1)
  expect(calls_in_order.index(:declaration_read)).to be < calls_in_order.index(:submission)
end

# One requirement of the captured catalogue, without the procedures that
# declare it: what the Evidence Broker answers when asked for it alone.
def catalogue_requirement(identifier)
  found = catalogue_requirement_node(catalogue_document, identifier)
  found.xpath('sdg:ReferenceFramework', SDG).each(&:remove)
  found.to_xml
end

def catalogue_publishing(code, title)
  document = catalogue_document
  catalogue_requirement_node(document, PROOF_OF_BIRTH).add_child(<<~XML)
    <sdg:ReferenceFramework>
      <sdg:Identifier>#{SecureRandom.uuid}</sdg:Identifier>
      <sdg:Title lang="EN">#{title}</sdg:Title>
      <sdg:RelatedTo><sdg:Identifier>#{code}</sdg:Identifier></sdg:RelatedTo>
      <sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Jurisdiction>
    </sdg:ReferenceFramework>
  XML
  document.to_xml
end

def catalogue_document = Nokogiri::XML(common_services_answer('eb_requirements_catalogue').first)

def catalogue_requirement_node(document, identifier)
  document.at_xpath("//sdg:Requirement[sdg:Identifier = '#{identifier}']", SDG)
end
