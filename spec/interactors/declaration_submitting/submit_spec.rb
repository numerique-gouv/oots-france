require 'rails_helper'

RSpec.describe DeclarationSubmitting::Submit do
  subject(:outcome) { described_class.call(reading:, gateway:, clock:) }

  let(:reading) { french_directories }
  let(:gateway) { gateway_accepting_submissions(message_id: 'lcm@domibus.eu') }
  let(:clock) { instance_double(Clock, now: Time.zone.parse('2026-12-02T10:00:00Z')) }
  let(:namespaces) { OotsNamespaces::NAMESPACES.merge('lcm' => 'urn:oasis:names:tc:ebxml-regrep:xsd:lcm:4.0') }

  before do
    allow(Settings).to receive_messages(lcm_party: 'CS-LCM-AP',
      lcm_authority: { id: '13002526500013', type_id: 'urn:cef.eu:names:identifier:EAS:0009' })
  end

  def submitted_body
    Nokogiri::XML(outcome.submission.message)
  end

  it 'hands the gateway the combined submission of what the directories publish' do
    outcome

    expect(gateway).to have_received(:submit).with(include('LifecycleManager'))
    expect(submitted_body.root.name).to eq('SubmitObjectsRequest')
    expect(submitted_body.xpath('//sdg:EvidenceTypeClassification', namespaces).map(&:text))
      .to include(FrenchDeclarationAnswers::STUDENT_STATUS)
  end

  it 'keeps the submission pending, under the id of the request and the identifier the gateway gave it' do
    expect(outcome.submission.reload).to have_attributes(state: 'pending', message_id: 'lcm@domibus.eu',
      request_id: submitted_body.root['id'], sent_at: clock.now)
    expect(Nokogiri::XML(outcome.submission.header).at_xpath('//eb:ConversationId', namespaces).text)
      .to eq(outcome.submission.request_id)
  end

  it 'draws another id for the next submission, once the first one has its outcome' do
    first = outcome.submission
    first.settle!(LcmSubmission::SUCCEEDED)

    second = described_class.call(reading:, gateway:, clock:).submission

    expect(second.request_id).not_to eq(first.request_id)
  end

  it 'records nothing in the exchange log' do
    outcome

    expect(AuditEvent.count).to eq(0)
  end

  context 'when the Data Service Directory does not answer' do
    let(:reading) do
      answers = french_answers.merge(
        { 'evidence-type-classification' => FrenchDeclarationAnswers::STUDENT_STATUS, 'country-code' => 'FR' } =>
          CommonServicesError.new('injoignable'),
      )
      french_directories(answers)
    end

    it 'sends nothing, and names the directory and its reason' do
      expect(outcome.error).to include(key: :common_services_refused, errors: [a_string_starting_with('Data Service Directory')])
      expect(gateway).not_to have_received(:submit)
      expect(LcmSubmission.count).to eq(0)
    end
  end

  context 'when a data service is published without sdg:DistributedAs' do
    let(:reading) { french_directories(french_answers(student_status_service: student_status_service(distributions: []))) }

    it 'sends nothing, and names the service, the element and the rule' do
      expect(outcome.error).to include(key: :declaration_incomplete,
        errors: include('data_services / ffffffff-0000-4000-8000-000000000006 / sdg:DistributedAs (R-LCM-SUB-S100)'))
      expect(gateway).not_to have_received(:submit)
    end
  end

  context 'with a submission the console opened, still preparing' do
    subject(:outcome) { described_class.call(reading:, gateway:, clock:, submission: preparing) }

    let(:preparing) { create(:lcm_submission, :preparing, opened_at: clock.now - 1.minute) }

    it 'fills it with the message rather than opening another' do
      expect(outcome.submission).to eq(preparing)
      expect(preparing.reload).to have_attributes(state: 'pending', message_id: 'lcm@domibus.eu',
        request_id: submitted_body.root['id'], opened_at: clock.now - 1.minute, sent_at: clock.now)
      expect(LcmSubmission.count).to eq(1)
    end

    context 'when its deadline is past' do
      let(:preparing) { create(:lcm_submission, :preparing, opened_at: clock.now - 61.minutes) }

      it 'sends nothing' do
        expect(outcome.error[:key]).to eq(:lcm_submission_expired)
        expect(gateway).not_to have_received(:submit)
      end
    end
  end

  context 'when a submission waits for its answer' do
    before { described_class.call!(reading:, gateway: gateway_accepting_submissions, clock:) }

    it 'sends nothing and says so' do
      expect(outcome.error[:key]).to eq(:lcm_submission_waiting)
      expect(gateway).not_to have_received(:submit)
    end
  end

  context 'when the one pending has outlived the deadline' do
    before do
      described_class.call!(reading:, gateway: gateway_accepting_submissions,
        clock: instance_double(Clock, now: clock.now - 61.minutes))
    end

    it 'sends a new one' do
      expect(outcome).to be_success
      expect(LcmSubmission.pending.count).to eq(2)
    end
  end

  context 'when the gateway refuses the submission with a fault' do
    let(:gateway) { instance_double(DomibusClient) }

    before { refuse_submissions(gateway) }

    it 'keeps it as not sent, with the fault' do
      expect(outcome.submission.reload).to have_attributes(state: 'not_sent', refusal: include(*refusal_cause))
    end
  end

  context 'when the gateway refuses the connection' do
    let(:gateway) { instance_double(DomibusClient) }

    before do
      allow(gateway).to receive(:submit) do
        raise Errno::ECONNREFUSED
      rescue Errno::ECONNREFUSED => e
        raise Faraday::ConnectionFailed, e
      end
    end

    it 'keeps it as not sent, with the cause' do
      expect(outcome.submission.reload).to have_attributes(state: 'not_sent', refusal: include('Connection refused'))
    end
  end

  context 'when the gateway refuses the request itself' do
    let(:gateway) { instance_double(DomibusClient) }

    before { allow(gateway).to receive(:submit).and_raise(Faraday::UnauthorizedError, 'the server responded with status 401') }

    it 'keeps it as not sent, rather than blocking the next one until the deadline' do
      expect(outcome.submission.reload).to be_not_sent
    end
  end

  context 'when the gateway host does not resolve' do
    let(:gateway) { instance_double(DomibusClient) }

    before do
      allow(gateway).to receive(:submit) do
        raise SocketError, 'getaddrinfo: Name or service not known'
      rescue SocketError => e
        raise Faraday::ConnectionFailed, e
      end
    end

    it 'keeps it as not sent' do
      expect(outcome.submission.reload).to be_not_sent
    end
  end

  context 'when the gateway accepts it without an identifier' do
    let(:gateway) { instance_double(DomibusClient) }

    before { allow(gateway).to receive(:submit).and_raise(UnreadableMessageError, 'pas de messageID') }

    it 'keeps it pending, the message having left' do
      expect(outcome.submission.reload).to have_attributes(state: 'pending', refusal: 'pas de messageID', message_id: nil)
    end
  end

  context 'when the connection is lost once the request was written' do
    let(:gateway) { instance_double(DomibusClient) }

    before do
      allow(gateway).to receive(:submit) do
        raise Errno::ECONNRESET
      rescue Errno::ECONNRESET => e
        raise Faraday::ConnectionFailed, e
      end
    end

    it 'keeps it pending, the message having possibly left' do
      expect(outcome.submission.reload).to be_unconfirmed
    end
  end

  # A timeout may follow a message the gateway accepted: its answer must still
  # settle it, and no other submission may cross it before its deadline.
  context 'when the gateway does not answer in time' do
    let(:gateway) { instance_double(DomibusClient) }

    before { allow(gateway).to receive(:submit).and_raise(Faraday::TimeoutError, 'execution expired') }

    it 'keeps it pending, with what happened' do
      expect(outcome.submission.reload).to have_attributes(state: 'pending', refusal: 'execution expired', message_id: nil)
      expect(outcome.submission).to be_unconfirmed
    end
  end

  context 'when the gateway settings are missing' do
    let(:gateway) { instance_double(DomibusClient) }

    before { allow(gateway).to receive(:submit).and_raise(ConfigurationError, 'URL_BASE_DOMIBUS manque') }

    it 'fails, and leaves no submission waiting' do
      expect(outcome.error).to include(key: :invalid_configuration, errors: ['URL_BASE_DOMIBUS manque'])
      expect(LcmSubmission.sole).to be_not_sent
    end
  end
end
