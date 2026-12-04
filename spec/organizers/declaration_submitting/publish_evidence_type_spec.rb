require 'rails_helper'

RSpec.describe DeclarationSubmitting::PublishEvidenceType do
  subject(:outcome) { described_class.call(reading:, gateway:, clock:, wording:, **target) }

  let(:reading) { french_directories(answers) }
  let(:answers) do
    french_answers.merge(
      { 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT } =>
        answer('Requirement', requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT)),
    )
  end
  let(:target) { { requirement_id: FrenchDeclarationAnswers::OTHER_REQUIREMENT } }
  let(:gateway) { gateway_accepting_submissions(message_id: 'lcm@domibus.eu') }
  let(:clock) { instance_double(Clock, now: Time.zone.parse('2026-12-03T10:00:00Z')) }
  let(:wording) do
    { titles: { 'EN' => 'Diploma', 'FR' => 'Diplôme' }, descriptions: { 'EN' => 'A diploma.', 'FR' => '' },
      formats: %w[application/pdf application/json], level_of_assurance: 'Substantial' }
  end
  let(:namespaces) { OotsNamespaces::NAMESPACES }

  before do
    allow(Settings).to receive_messages(lcm_party: 'CS-LCM-AP', lcm_response_timeout: 60.minutes, common_services_environment: 'acc',
      lcm_authority: { id: '13002526500013', type_id: 'urn:cef.eu:names:identifier:EAS:0009' })
  end

  def submitted = Nokogiri::XML(outcome.submission.message)

  def classifications(element) = submitted.xpath("//sdg:#{element}/sdg:EvidenceTypeClassification", namespaces).map(&:text)

  describe 'adding an evidence type to a requirement France declares nothing for' do
    let(:added) { (classifications('EvidenceType') - [FrenchDeclarationAnswers::STUDENT_STATUS, FrenchDeclarationAnswers::ATTESTATION]).sole }

    it 'submits what was published, plus the new type under a French classification of the environment' do
      expect(classifications('EvidenceType')).to include(FrenchDeclarationAnswers::STUDENT_STATUS, FrenchDeclarationAnswers::ATTESTATION)
      expect(added).to match(%r{\Ahttps://sr\.acc\.oots\.tech\.ec\.europa\.eu/evidencetypeclassifications/FR/\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z})
    end

    it 'gives its data service both formats and its type none, and the same names to both' do
      service = submitted.xpath('//sdg:DataServiceEvidenceType', namespaces).find { |found| found.at_xpath('sdg:EvidenceTypeClassification', namespaces).text == added }
      type = submitted.xpath('//sdg:EvidenceType', namespaces).find { |found| found.at_xpath('sdg:EvidenceTypeClassification', namespaces).text == added }

      expect(service.xpath('sdg:DistributedAs/sdg:Format', namespaces).map(&:text)).to eq(%w[application/json application/pdf])
      expect(type.xpath('sdg:StructuredEvidenceTypeDistribution', namespaces)).to be_empty
      expect(service.xpath('sdg:Title', namespaces).map(&:text)).to eq(type.xpath('sdg:Title', namespaces).map(&:text))
    end

    it 'carries the requirement as the catalogue publishes it, and a combination of the new type pointing to it' do
      expect(submitted.xpath('//sdg:Requirement/sdg:Identifier', namespaces).map(&:text)).to include(FrenchDeclarationAnswers::OTHER_REQUIREMENT)
      expect(submitted.xpath('//sdg:EvidenceTypeList/sdg:Name', namespaces).map(&:text)).to include('Diploma')
    end
  end

  describe 'changing a published evidence type' do
    let(:target) { { classification: FrenchDeclarationAnswers::STUDENT_STATUS } }
    let(:wording) { super().merge(formats: ['application/json']) }

    it 'keeps its classification and the identifier of its service' do
      expect(classifications('DataServiceEvidenceType')).to eq([FrenchDeclarationAnswers::STUDENT_STATUS])
      expect(submitted.xpath('//sdg:DataServiceEvidenceType/sdg:Identifier', namespaces).map(&:text))
        .to eq(['ffffffff-0000-4000-8000-000000000006'])
    end
  end

  context 'when the Evidence Broker does not answer' do
    let(:answers) { super().merge({} => CommonServicesError.new('injoignable')) }

    it 'names it, and sends nothing' do
      expect(outcome.error).to include(key: :common_services_refused, errors: [a_string_starting_with('Evidence Broker')])
      expect(gateway).not_to have_received(:submit)
    end
  end

  context 'when a submission waits for its answer' do
    before { create(:lcm_submission, sent_at: clock.now - 1.minute) }

    it 'says so, and sends nothing' do
      expect(outcome.error[:key]).to eq(:lcm_submission_waiting)
      expect(gateway).not_to have_received(:submit)
    end
  end

  context 'when the deployment names no LCM party' do
    before { allow(Settings).to receive(:lcm_party).and_raise(ConfigurationError, 'IDENTIFIANT_PARTIE_LCM manque') }

    it 'names the variable, and sends nothing' do
      expect(outcome.error).to include(key: :invalid_configuration, errors: ['IDENTIFIANT_PARTIE_LCM manque'])
      expect(gateway).not_to have_received(:submit)
    end
  end

  context 'when France already publishes a combination for the requirement' do
    let(:target) { { requirement_id: FrenchDeclarationAnswers::REQUIREMENT } }

    it 'submits the new type as an alternative beside it' do
      expect(submitted.xpath('//sdg:EvidenceTypeList', namespaces).size).to eq(2)
    end
  end

  context 'when the requirement is unknown to the catalogue' do
    let(:answers) { super().merge({ 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT } => refusal('EB:ERR:0001')) }

    it 'says so, and sends nothing' do
      expect(outcome.error).to include(key: :unknown_requirement, errors: [FrenchDeclarationAnswers::OTHER_REQUIREMENT])
      expect(gateway).not_to have_received(:submit)
    end
  end

  context 'when the change would withdraw a format published with a data model' do
    let(:target) { { classification: FrenchDeclarationAnswers::STUDENT_STATUS } }
    let(:wording) { super().merge(formats: ['application/pdf']) }

    it 'refuses under its own key, and sends nothing' do
      expect(outcome.error).to include(key: :modelled_format_withdrawn, errors: ['application/json'])
      expect(gateway).not_to have_received(:submit)
    end
  end
end
