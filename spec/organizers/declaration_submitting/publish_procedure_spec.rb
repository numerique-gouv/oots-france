require 'rails_helper'

RSpec.describe DeclarationSubmitting::PublishProcedure do
  subject(:outcome) { described_class.call(reading:, gateway:, clock:, wording:, **target) }

  let(:reading) { french_directories(answers) }
  let(:answers) do
    french_answers.merge(
      { 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT } =>
        answer('Requirement', requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT)),
    )
  end
  let(:target) { {} }
  let(:gateway) { gateway_accepting_submissions(message_id: 'lcm@domibus.eu') }
  let(:clock) { instance_double(Clock, now: Time.zone.parse('2026-12-17T10:00:00Z')) }
  let(:wording) do
    { procedure_code: '00', titles: { 'EN' => 'Test procedure', 'FR' => '' },
      requirements: [FrenchDeclarationAnswers::REQUIREMENT, FrenchDeclarationAnswers::OTHER_REQUIREMENT] }
  end
  let(:namespaces) { OotsNamespaces::NAMESPACES }
  let(:t1) { '11111111-0000-4000-8000-000000000001' }

  before do
    allow(Settings).to receive_messages(lcm_party: 'CS-LCM-AP', common_services_environment: 'acc',
      lcm_authority: { id: '13002526500013', type_id: 'urn:cef.eu:names:identifier:EAS:0009' })
  end

  def submitted = Nokogiri::XML(outcome.submission.message)

  def frameworks = submitted.xpath('//sdg:ReferenceFramework', namespaces)

  def submitted_framework(identifier) = frameworks.find { |found| found.at_xpath('sdg:Identifier', namespaces).text == identifier }

  def requirements = submitted.xpath('//sdg:Requirement/sdg:Identifier', namespaces).map(&:text)

  # The requirements a procedure rests on, read through the associations of
  # the message rather than in the declaration it was drawn from.
  def derived_from(identifier)
    object = submitted_framework(identifier).ancestors.find { |node| node.name == 'RegistryObject' }['id']
    submitted.xpath("//rim:RegistryObject[contains(@type, 'DerivesFromReferenceFramework')][@targetObject='#{object}']", namespaces).map do |association|
      submitted.at_xpath("//rim:RegistryObject[@id='#{association['sourceObject']}']//sdg:Requirement/sdg:Identifier", namespaces).text
    end
  end

  # CA9 and CA10 of OOTS-440.
  describe 'adding a procedure' do
    let(:added) { (frameworks.map { |found| found.at_xpath('sdg:Identifier', namespaces).text } - [t1, '22222222-0000-4000-8000-000000000002']).sole }

    it 'submits what was published, plus a French procedure under a UUID, code 00, with its English title' do
      expect(submitted_framework(t1)).not_to be_nil
      expect(added).to match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
      expect(submitted_framework(added).at_xpath('sdg:RelatedTo/sdg:Identifier', namespaces).text).to eq('00')
      expect(submitted_framework(added).at_xpath('sdg:Jurisdiction/sdg:AdminUnitLevel1', namespaces).text).to eq('FR')
      expect(submitted_framework(added).xpath('sdg:Title', namespaces).map { |title| [title['lang'], title.text] }).to eq([['EN', 'Test procedure']])
    end

    it 'carries both requirements, the new one as the catalogue publishes it, each derived from the procedure' do
      expect(requirements).to contain_exactly(FrenchDeclarationAnswers::REQUIREMENT, FrenchDeclarationAnswers::OTHER_REQUIREMENT)
      expect(derived_from(added)).to contain_exactly(FrenchDeclarationAnswers::REQUIREMENT, FrenchDeclarationAnswers::OTHER_REQUIREMENT)
    end
  end

  # CA12 of OOTS-440.
  describe 'changing a procedure to rest on another requirement' do
    let(:target) { { procedure_id: t1 } }
    let(:wording) { super().merge(procedure_code: 'T1', requirements: [FrenchDeclarationAnswers::OTHER_REQUIREMENT]) }

    it 'keeps its identifier, and links it to the requirement chosen alone' do
      expect(derived_from(t1)).to eq([FrenchDeclarationAnswers::OTHER_REQUIREMENT])
      expect(requirements).to include(FrenchDeclarationAnswers::REQUIREMENT)
    end
  end

  it 'refuses a procedure the directories no longer publish, and sends nothing' do
    target[:procedure_id] = 'ffffffff-0000-4000-8000-000000000000'

    expect(outcome).to be_failure
    expect(outcome.error).to include(key: :procedure_unpublished)
    expect(gateway).not_to have_received(:submit)
  end

  it 'refuses a requirement the catalogue does not hold, and sends nothing' do
    unknown = 'https://sr.oots.tech.ec.europa.eu/requirements/ffffffff-0000-4000-8000-00000000000f'
    answers[{ 'requirement-id' => unknown }] = refusal('EB:ERR:0001')
    wording[:requirements] = [unknown]

    expect(outcome).to be_failure
    expect(outcome.error).to include(key: :unknown_requirement)
    expect(gateway).not_to have_received(:submit)
  end
end
