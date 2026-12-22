require 'rails_helper'

# What the message carries is `DeclarationSubmitting::PublishEvidenceType`'s to
# prove; here, that the job reads, submits into the submission the console
# opened, and keeps what stopped it.
RSpec.describe PublishRevisionJob do
  include ActiveJob::TestHelper

  subject(:perform) { described_class.perform_now(submission, wording, { classification: FrenchDeclarationAnswers::STUDENT_STATUS }) }

  let(:submission) { create(:lcm_submission, :preparing) }
  let(:answers) { french_answers }
  let(:gateway) { gateway_accepting_submissions(message_id: 'lcm@domibus.eu') }
  let(:wording) do
    { titles: { 'EN' => 'Student status', 'FR' => 'Statut étudiant' }, descriptions: { 'EN' => '', 'FR' => '' },
      formats: %w[application/json application/pdf], level_of_assurance: 'Substantial' }
  end
  let(:namespaces) { OotsNamespaces::NAMESPACES }

  before do
    allow(Settings).to receive_messages(lcm_party: 'CS-LCM-AP', common_services_environment: 'acc',
      lcm_authority: { id: '13002526500013', type_id: 'urn:cef.eu:names:identifier:EAS:0009' })
    allow(Directories::FrenchDeclaration).to receive(:new).and_return(french_directories(answers))
    allow(DomibusClient).to receive(:new).and_return(gateway)
  end

  # CA1 and CA3 of OOTS-397.
  it 'submits everything the directories publish for France, with the change, into the submission opened' do
    perform

    expect(Directories::FrenchDeclaration).to have_received(:new).with(no_args)
    expect(submission.reload).to have_attributes(state: 'pending', message_id: 'lcm@domibus.eu')
    classifications = Nokogiri::XML(submission.message).xpath('//sdg:EvidenceType/sdg:EvidenceTypeClassification', namespaces).map(&:text)
    expect(classifications).to include(FrenchDeclarationAnswers::STUDENT_STATUS, FrenchDeclarationAnswers::ATTESTATION)
    expect(LcmSubmission.count).to eq(1)
  end

  # CA2 and CA10 of OOTS-488: the requirement is read from the catalogue, France publishing nothing for it.
  context 'when a published type is taken up for another requirement' do
    subject(:perform) do
      described_class.perform_now(submission, {},
        { requirement_id: FrenchDeclarationAnswers::OTHER_REQUIREMENT, reused: FrenchDeclarationAnswers::ATTESTATION, reused_name: 'Attestation' })
    end

    let(:answers) do
      french_answers.merge({ 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT } =>
        answer('Requirement', requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT)))
    end

    it 'submits one combination more, naming the type already published, and the requirement' do
      perform

      expect(submission.reload).to have_attributes(state: 'pending')
      message = Nokogiri::XML(submission.message)
      expect(message.xpath('//sdg:EvidenceTypeList', namespaces).size).to eq(2)
      expect(message.xpath("//sdg:EvidenceType[sdg:EvidenceTypeClassification='#{FrenchDeclarationAnswers::ATTESTATION}']", namespaces).size).to eq(1)
      expect(message.xpath("//sdg:Requirement[sdg:Identifier='#{FrenchDeclarationAnswers::OTHER_REQUIREMENT}']", namespaces).size).to eq(1)
    end
  end

  context 'when the directories, read again, already publish the type alone for the requirement' do
    subject(:perform) do
      described_class.perform_now(submission, {},
        { requirement_id: FrenchDeclarationAnswers::REQUIREMENT, reused: FrenchDeclarationAnswers::ATTESTATION, reused_name: 'Attestation' })
    end

    let(:answers) do
      alone = evidence_type_list(identifier: 'eeeeeeee-0000-4000-8000-000000000099', types: [attestation_type])
      french_answers.merge({ 'requirement-id' => FrenchDeclarationAnswers::REQUIREMENT, 'country-code' => 'FR' } =>
        answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [evidence_type_list, alone])))
    end

    it 'sends nothing, and names the type' do
      perform

      expect(submission.reload).to have_attributes(state: 'not_sent', failure: 'evidence_type_already_alone', failure_details: ['Attestation'])
      expect(gateway).not_to have_received(:submit)
    end
  end

  # CA9 of OOTS-488.
  context 'when the type taken up is no longer published, read again' do
    subject(:perform) do
      described_class.perform_now(submission, {},
        { requirement_id: FrenchDeclarationAnswers::REQUIREMENT, reused: "#{FrenchDeclarationAnswers::ATTESTATION}0", reused_name: 'Attestation' })
    end

    it 'sends nothing, and names the type' do
      perform

      expect(submission.reload).to have_attributes(state: 'not_sent', failure: 'evidence_type_unpublished', failure_details: ['Attestation'])
      expect(gateway).not_to have_received(:submit)
    end
  end

  # CA7 of OOTS-397.
  context 'when the Evidence Broker does not answer' do
    let(:answers) { super().merge({} => CommonServicesError.new('injoignable')) }

    it 'keeps it as the outcome, and sends nothing' do
      perform

      expect(submission.reload).to have_attributes(state: 'not_sent', failure: 'common_services_refused',
        failure_details: [a_string_starting_with('Evidence Broker')])
      expect(gateway).not_to have_received(:submit)
    end
  end

  context 'when the gateway refuses the message' do
    before { allow(gateway).to receive(:submit).and_raise(SubmissionRefused, 'EBMS:0003 Receiver party could not be found') }

    it 'keeps what the gateway said, as the command does' do
      perform

      expect(submission.reload).to have_attributes(state: 'not_sent', refusal: include('EBMS:0003'), failure: nil)
    end
  end

  # CA13 of OOTS-440: a procedure saved goes the same way, its origin choosing
  # what is applied before the submission.
  context 'when the console saved a procedure' do
    subject(:perform) { described_class.perform_now(submission, wording, {}) }

    let(:submission) { create(:lcm_submission, :preparing, origin: LcmSubmission::PROCEDURE) }
    let(:wording) { { procedure_code: '00', titles: { 'EN' => 'Test procedure', 'FR' => '' }, requirements: [FrenchDeclarationAnswers::REQUIREMENT] } }

    it 'reads past the cache, adds the procedure to everything France publishes, and submits it into the submission opened' do
      perform

      expect(Directories::FrenchDeclaration).to have_received(:new).with(no_args)
      expect(submission.reload).to have_attributes(state: 'pending', message_id: 'lcm@domibus.eu')
      codes = Nokogiri::XML(submission.message).xpath('//sdg:ReferenceFramework/sdg:RelatedTo/sdg:Identifier', namespaces).map(&:text)
      expect(codes).to contain_exactly('T1', 'T2', '00')
    end
  end

  # Enqueued as the console enqueues it: the wording the form gives survives
  # the serialisation of the queue.
  it 'submits what the console opened, once played from the queue' do
    form = EvidenceTypeForm.new(published: [], title_en: 'Student status', title_fr: 'Statut étudiant', description_en: '',
      description_fr: '', formats: %w[application/json application/pdf], level_of_assurance: 'Substantial')
    opened = DeclarationSubmitting::OpenPublication.call(origin: LcmSubmission::EVIDENCE_TYPE, wording: form.wording, target: { classification: FrenchDeclarationAnswers::STUDENT_STATUS })

    perform_enqueued_jobs

    expect(opened.submission.reload).to have_attributes(state: 'pending', message_id: 'lcm@domibus.eu')
  end

  # Another may have opened since: two submissions would cross (§3.1).
  context 'when the job runs past the deadline of its submission' do
    let(:submission) { create(:lcm_submission, :preparing, opened_at: 61.minutes.ago) }

    it 'sends nothing, and says so' do
      perform

      expect(gateway).not_to have_received(:submit)
      expect(submission.reload).to have_attributes(state: 'not_sent', failure: 'lcm_submission_expired')
    end
  end

  context 'when an unforeseen error stops it' do
    before { allow(DeclarationSubmitting::PublishEvidenceType).to receive(:call).and_raise(NoMethodError, 'undefined method') }

    it 'keeps it as the outcome, nothing having left, and lets the error through' do
      expect { perform }.to raise_error(NoMethodError)

      expect(submission.reload).to have_attributes(state: 'not_sent', failure: 'lcm_submission_interrupted',
        failure_details: ['NoMethodError: undefined method'])
    end
  end

  context 'when an unforeseen error stops it once the message is composed' do
    before { allow(gateway).to receive(:submit).and_raise(NoMethodError, 'undefined method') }

    it 'leaves it pending, the message having perhaps left, and says what stopped it' do
      expect { perform }.to raise_error(NoMethodError)

      expect(submission.reload).to have_attributes(state: 'pending', failure: nil, refusal: 'NoMethodError: undefined method')
    end
  end

  it 'does nothing for a submission already handed to the gateway' do
    submission.prepared!(request_id: 'urn:uuid:déjà', header: '<h/>', message: '<m/>', sent_at: Time.current)

    perform

    expect(Directories::FrenchDeclaration).not_to have_received(:new)
    expect(gateway).not_to have_received(:submit)
  end

  it 'does nothing for a submission no longer preparing' do
    submission.abandon!(:common_services_refused, [])

    perform

    expect(Directories::FrenchDeclaration).not_to have_received(:new)
    expect(gateway).not_to have_received(:submit)
  end
end
