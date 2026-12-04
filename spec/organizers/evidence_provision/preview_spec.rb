require 'rails_helper'

# Chapter 4.9 on France's side as a provider, played through the whole receiving
# path: `IncomingMessage::Process` opens and reopens the exchange, the answer
# chain chooses, the preview space decides, and the jobs answer later.
RSpec.describe 'The preview France offers as a provider' do
  include ActiveSupport::Testing::TimeHelpers
  include ActiveJob::TestHelper

  PREVIEW_CAPTURED_AT = '2026-08-11T09:22:22.000Z'.freeze
  RS = { 'rs' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rs:4.0', **SlotReading::NAMESPACES }.freeze

  # The captured request asks for a type of another member state, which France
  # does not serve (`ServedEvidenceType`): every envelope of this file asks for
  # one it declares instead, the procedure it names left as captured.
  def real_envelope(name)
    document = Nokogiri::XML(super)
    rewrite_body(document) { |body| asking_for_a_served_type(body) }

    document.to_xml
  end

  let(:submitted) { [] }
  let(:gateway) { instance_double(DomibusClient) }
  let(:first) { request_asking_preview }

  before do
    travel_to(Time.zone.parse(PREVIEW_CAPTURED_AT))
    allow(DomibusClient).to receive(:new).and_return(gateway)
    allow(gateway).to receive(:submit) do |envelope|
      submitted << envelope
      instance_double(SubmittedMessageParser, message_id: "soumis-#{submitted.size}")
    end
  end

  def deliver(message, id)
    allow(gateway).to receive(:retrieve).with(id).and_return(message)
    IncomingMessage::Process.call(message_id: id, uuid: Oots::SequentialUuids.new(prefix: "1a2b3c4d-#{id.delete('^0-9').rjust(4, '0')}-4000-8000"))
  end

  def body_of(envelope)
    Nokogiri::XML(Base64.decode64(Nokogiri::XML(envelope).at_xpath('//payload/value').text).force_encoding('UTF-8'))
  end

  def attachment_of(envelope) = Base64.decode64(Nokogiri::XML(envelope).xpath('//payload').last.at_xpath('value').text)

  def exception_of(document) = document.at_xpath('//rs:Exception', RS)

  def slot(document, name) = document.at_xpath("//rim:Slot[@name='#{name}']//rim:Value", RS)&.text

  def location = PreviewSession.sole.location

  def second(**, &) = second_request(location:, **, &)

  describe 'the first request' do
    before { deliver(first, 'm001') }

    # CA1: `rs:AuthorizationExceptionType`, `EDM:ERR:0002`, `PreviewRequired`.
    it 'is answered with the exception sending the user to the preview space' do
      exception = exception_of(body_of(submitted.sole))

      expect(exception.attributes.transform_values(&:value)).to include(
        'type' => 'rs:AuthorizationExceptionType', 'code' => 'EDM:ERR:0002', 'severity' => EdmException::PREVIEW_REQUIRED,
      )
      expect(slot(body_of(submitted.sole), 'PreviewLocation')).to eq(location)
    end

    # CA6, with a deployment in http as the suite runs: the address is under
    # `URL_OOTS_FRANCE`, carries a UUID v4 and nothing a return could collide with.
    it 'issues an address of this deployment, unpredictable and short' do
      expect(location)
        .to match(%r{\A#{Settings.oots_france_url}/previsualisation/v2\.0/\h{8}-\h{4}-4\h{3}-[89ab]\h{3}-\h{12}\z})
      expect(location.size).to be <= 256
    end

    # RG18: not a failure — the exchange waits for its second request.
    it 'leaves the exchange waiting for the second request' do
      expect(Exchange.sole).to have_attributes(status: 'preview_required', preview_location: location)
    end

    # CA26: chapter 4.8 §3.2 asks for the address issued.
    it 'journals the address it issued with the exception' do
      expect(AuditEvent.find_by(event_type: 'error_sent')).to have_attributes(preview_location: location,
        edm_error_code: 'EDM:ERR:0002')
    end
  end

  # CA3 and CA4: the flag decides only where a document would go.
  describe 'what the flag does not change' do
    it 'serves a request whose flag is false' do
      deliver(request_asking_preview('false'), 'm001')

      expect(body_of(submitted.sole).root['status']).to end_with('Success')
      expect(PreviewSession.count).to eq(0)
    end

    def asking_preview_for(procedure)
      envelope_with_body('requete') do |body|
        body.dup.force_encoding(Encoding::UTF_8).sub(PreviewRequests::FLAG, '\\1true')
          .sub(/(<rim:Slot name="Procedure">.*?<rim:Value>)[^<]*/m, "\\1#{procedure}")
      end
    end

    it 'refuses a type it does not serve without preview' do
      unserved = envelope_with_body('requete') do |body|
        body.dup.force_encoding(Encoding::UTF_8).sub(PreviewRequests::FLAG, '\\1true')
          .sub(Fixtures::SERVED_TYPE, Fixtures::UNSERVED_TYPE)
      end

      deliver(unserved, 'm001')

      expect(exception_of(body_of(submitted.sole))['code']).to eq('EDM:ERR:0004')
      expect(PreviewSession.count).to eq(0)
    end

    it 'defers the procedure answered later without preview' do
      deliver(asking_preview_for(ProcedureCode::BIRTH_REGISTRATION), 'm001')

      expect(slot(body_of(submitted.sole), 'ResponseAvailableDateTime')).to be_present
      expect(PreviewSession.count).to eq(0)
    end

    # CA5: a flag nobody can read is not a flag set to false.
    it 'refuses a flag that is not a boolean, naming the schema' do
      deliver(request_asking_preview('peut-être'), 'm001')

      expect(exception_of(body_of(submitted.sole))).to have_attributes(
        attributes: include('code' => having_attributes(value: 'EDM:ERR:0003'),
          'detail' => having_attributes(value: PreviewConformance::BOOLEAN_SCHEMA)),
      )
    end
  end

  describe 'the second request, on the 2.0 line' do
    before { deliver(first, 'm001') }

    let(:second_id) { SecureRandom.uuid }
    let(:following) { second(exchange_id: first.exchange_id, request_id: second_id) }

    # CA15: no answer before the user decides, and the row stays open.
    it 'is answered nothing while the user has not decided' do
      deliver(following, 'm002')

      expect(submitted.size).to eq(1)
      expect(Exchange.sole).to have_attributes(status: 'pending', request_id: "urn:uuid:#{second_id}")
    end

    # CA15: T1 does not close it — T3 does.
    it 'is left alone by the expiry sweep of T1' do
      deliver(following, 'm002')

      travel(10.minutes) { expect(Exchange.expired).to be_empty }
    end

    # CA13 and CA16: decided after the request arrived, the answer goes by job.
    it 'carries the document the user saw once they accept' do
      deliver(following, 'm002')
      seen = PreviewSession.sole.document_bytes
      perform_enqueued_jobs { PreviewSession.sole.decide!(accepted: true) && AnswerPreviewedRequestJob.perform_later(PreviewSession.sole.id) }

      answer = body_of(submitted.last)
      expect(answer.root['status']).to end_with('Success')
      expect(answer.root['requestId']).to eq("urn:uuid:#{second_id}")
      expect(Digest::SHA256.hexdigest(attachment_of(submitted.last))).to eq(Digest::SHA256.hexdigest(seen))
      expect(Nokogiri::XML(submitted.last).to_s).to include(first.exchange_id)
      expect(Exchange.sole.status).to eq('delivered')
    end

    # `R-EDM-REQ_EDM-RESP-15` and `-16`, `R-ebMS_EDM-RESP-01` and `-02`: the
    # answer to the second request announces the provider that request names,
    # which need not be the one the first named.
    describe 'the provider it announces' do
      # CA6 of OOTS-329 on every path: the header names another platform than
      # the first request, and the answer goes back to it.
      let(:platform) { ['0671516647', 'urn:cef.eu:names:identifier:EAS:0208'] }
      let(:following) do
        named_provider = second(exchange_id: first.exchange_id, request_id: second_id) do |body|
          body.sub(Fixtures::PROVIDER_AGENT) do
            '<sdg:Agent><sdg:Identifier schemeID="urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR">' \
              '00000000-0000-0000-0000-000000000000</sdg:Identifier>' \
              '<sdg:Name lang="EN">FR - Test Evidence Provider</sdg:Name></sdg:Agent>'
          end
        end
        readdressed(named_provider, 'originalSender', id: platform.first, type: platform.last)
      end

      let(:named) do
        ['00000000-0000-0000-0000-000000000000', 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR']
      end

      def announced
        agent = body_of(submitted.last).at_xpath("//rim:Slot[@name='EvidenceProvider']//sdg:Identifier", RS)
        journalled = AuditEvent.where(event_type: 'response_sent').last

        [[agent.text, agent['schemeID']], [journalled.providing_authority_id, journalled.providing_authority_scheme]]
      end

      def addressed
        recipient = Nokogiri::XML(submitted.last)
          .at_xpath("//eb:Property[@name='finalRecipient']", OotsNamespaces::NAMESPACES)
        [recipient.text, recipient['type']]
      end

      it 'is the second request\'s once the user had accepted before it arrived' do
        PreviewSession.sole.decide!(accepted: true)
        deliver(following, 'm002')

        expect(announced).to eq([named] * 2)
        expect(addressed).to eq(platform)
      end

      it 'is the second request\'s once the user accepts after it was held' do
        deliver(following, 'm002')
        perform_enqueued_jobs do
          PreviewSession.sole.decide!(accepted: true) && AnswerPreviewedRequestJob.perform_later(PreviewSession.sole.id)
        end

        expect(announced).to eq([named] * 2)
        expect(addressed).to eq(platform)
      end

      it 'is the second request\'s on the empty list of a user who used nothing' do
        PreviewSession.sole.decide!(accepted: false)
        deliver(following, 'm002')

        expect(announced).to eq([named] * 2)
        expect(addressed).to eq(platform)
      end
    end

    # The gateway refusing the late answer settles the exchange, as it would on
    # arrival, and lets the job record the failure.
    it 'settles the exchange in failure when the gateway refuses the late answer' do
      deliver(following, 'm002')
      allow(gateway).to receive(:submit).and_raise(Faraday::ConnectionFailed, 'refusé')
      PreviewSession.sole.decide!(accepted: true)

      expect { AnswerPreviewedRequestJob.perform_now(PreviewSession.sole.id) }.to raise_error(Faraday::ConnectionFailed)
      expect(Exchange.sole.status).to eq('failed')
      expect(PreviewSession.sole).to have_attributes(document: nil, second_request: nil)
    end

    # CA5 of OOTS-369: the same sentence as on arrival, `AbandonsExchange`
    # holding it for both paths, and the session concluded.
    it 'abandons the exchange in the words of an arrival when the gateway refuses the late answer' do
      deliver(following, 'm002')
      allow(gateway).to receive(:submit).and_raise(Faraday::ConnectionFailed, 'refusé')
      PreviewSession.sole.decide!(accepted: true)

      expect { AnswerPreviewedRequestJob.perform_now(PreviewSession.sole.id) }.to raise_error(Faraday::ConnectionFailed)
      expect(Exchange.sole).to have_attributes(status: 'failed', edm_error_code: nil,
        error_description: start_with("L'échange a échoué"))
      expect(PreviewSession.sole.status).to eq('answered')
    end

    # The second request is read again from what the session kept, whose body
    # is rewritten here into one that no longer parses.
    it 'abandons the exchange when the held request can no longer be read' do
      deliver(following, 'm002')
      PreviewSession.sole.decide!(accepted: true)
      held = Nokogiri::XML(PreviewSession.sole.second_request)
      held.at_xpath('//payload/value').content = Base64.strict_encode64('<illisible')
      PreviewSession.sole.update_column(:second_request, held.to_xml)

      expect { AnswerPreviewedRequestJob.perform_now(PreviewSession.sole.id) }.to raise_error(UnreadableMessageError)
      expect(Exchange.sole).to have_attributes(status: 'failed',
        error_description: start_with(I18n.t('interactors.abandons_exchange.unreadable')))
      expect(PreviewSession.sole.status).to eq('answered')
    end

    it 'settles the exchange on the cause the gateway gives a refused late answer' do
      deliver(following, 'm002')
      # The real client that refuses, built past the double this file hands out.
      allow(DomibusClient).to receive(:new).with(connection: anything).and_call_original
      refuse_submissions(gateway)
      PreviewSession.sole.decide!(accepted: true)

      expect { AnswerPreviewedRequestJob.perform_now(PreviewSession.sole.id) }.to raise_error(SubmissionRefused)
      expect(Exchange.sole.error_description).to include(*refusal_cause)
      expect(AuditEvent.find_by!(event_type: 'answer_not_sent').detail).to include(*refusal_cause)
    end

    # CA14: nothing accepted, an empty list and no attachment.
    it 'carries an empty list when the user decided first to use nothing' do
      PreviewSession.sole.decide!(accepted: false)
      deliver(following, 'm002')

      answer = body_of(submitted.last)
      expect(answer.root['status']).to end_with('Success')
      expect(answer.xpath('/*/rim:RegistryObjectList/*', RS)).to be_empty
      expect(Nokogiri::XML(submitted.last).xpath('//payload').size).to eq(1)
      expect(PreviewSession.sole).to have_attributes(status: 'answered', document: nil, decision: nil)
      expect(Exchange.sole.status).to eq('declined')
    end

    # CA9: what carries the subject goes with the answer.
    it 'erases what it kept once it has answered' do
      PreviewSession.sole.decide!(accepted: true)
      deliver(following, 'm002')

      expect(PreviewSession.sole).to have_attributes(status: 'answered', document: nil, first_request: nil)
    end

    # CA19: an address France did not issue, or under another exchange.
    it 'refuses an address France never issued, without echoing it' do
      deliver(second_request(location: 'https://oots.example/previsualisation/inconnue', exchange_id: first.exchange_id),
        'm002')

      refused = body_of(submitted.last)
      expect(exception_of(refused)['code']).to eq('EDM:ERR:0003')
      expect(exception_of(refused)['detail']).to eq(EvidenceProvision::PreviewAnswers::UNKNOWN_PREVIEW)
      expect(slot(refused, 'PreviewLocation')).to be_nil
    end

    it 'refuses the address under another exchange' do
      deliver(second(exchange_id: SecureRandom.uuid), 'm002')

      expect(exception_of(body_of(submitted.last))['detail']).to eq(EvidenceProvision::PreviewAnswers::UNKNOWN_PREVIEW)
    end

    it 'refuses an address already answered' do
      PreviewSession.sole.decide!(accepted: true)
      deliver(following, 'm002')
      deliver(second(exchange_id: first.exchange_id), 'm003')

      expect(exception_of(body_of(submitted.last))['code']).to eq('EDM:ERR:0003')
    end

    # CA24: past T2 with no second request, the timeout.
    it 'refuses a second request arriving past T2' do
      travel(17.minutes) { deliver(following, 'm002') }

      expect(exception_of(body_of(submitted.last))['code']).to eq('EDM:ERR:0005')
    end

    # The sweep answers the timeout before it destroys what is past T2 + T3,
    # so a request held to the very end is still answered.
    it 'answers the timeout even in the run that destroys the row' do
      deliver(following, 'm002')
      travel(57.minutes) { ExpirePreviewSessionsJob.perform_now }

      expect(exception_of(body_of(submitted.last))['code']).to eq('EDM:ERR:0005')
      expect(PreviewSession.count).to eq(0)
    end

    # CA1 and CA4 of OOTS-307: a link nobody opened expires at T2, and the
    # second request already held is answered then rather than at T3.
    it 'answers the timeout at T2 to a second request held for a link nobody opened' do
      deliver(following, 'm002')
      travel(17.minutes) { ExpirePreviewSessionsJob.perform_now }

      answer = body_of(submitted.last)
      expect(exception_of(answer).attributes.transform_values(&:value))
        .to include('type' => 'rs:TimeoutExceptionType', 'code' => 'EDM:ERR:0005')
      expect(answer.root['requestId']).to eq("urn:uuid:#{second_id}")
      expect(slot(answer, 'PreviewLocation')).to be_nil
      expect(Nokogiri::XML(submitted.last).to_s).to include(first.exchange_id, first.conversation_id)
      expect(AuditEvent.where(event_type: 'error_sent').pluck(:edm_error_code)).to include('EDM:ERR:0005')
      expect(AuditEvent.find_by(event_type: 'preview_decided').detail).to eq(AuditEvent::UNDECIDED)
      expect(PreviewSession.sole).to have_attributes(status: 'expired', first_request: nil, document: nil,
        second_request: nil)
    end

    # CA3 of OOTS-307: opened within T2, the link waits for T3.
    it 'answers nothing at T2 for a link opened in time' do
      PreviewSession.sole.visited!
      deliver(following, 'm002')
      travel(17.minutes) { ExpirePreviewSessionsJob.perform_now }

      expect(submitted.size).to eq(1)
      expect(PreviewSession.sole).to be_openable
    end

    # CA25: past T3, the sweep answers the timeout and says the user left.
    it 'answers the timeout once T3 runs out on an undecided user' do
      PreviewSession.sole.visited!
      deliver(following, 'm002')
      travel(41.minutes) { perform_enqueued_jobs { ExpirePreviewSessionsJob.perform_now } }

      expect(exception_of(body_of(submitted.last))['code']).to eq('EDM:ERR:0005')
      expect(AuditEvent.find_by(event_type: 'preview_decided').detail).to eq(AuditEvent::UNDECIDED)
      expect(PreviewSession.sole).to have_attributes(status: 'expired', second_request: nil)
    end
  end

  # The identity check of chapter 4.9 §2 failed: steps 19-20 answer the
  # second request `rs:AuthenticationExceptionType`, `EDM:ERR:0001`.
  describe 'the second request of an address the identity check concluded' do
    before { deliver(first, 'm001') }

    let(:following) { second(exchange_id: first.exchange_id) }

    def failed_identification = PreviewSession.sole.fail_identification!(PreviewSession::MISMATCHED)

    def answered_exception = exception_of(body_of(submitted.last))

    # Failed before the second request came: answered EDM:ERR:0001, without
    # PreviewLocation, instead of being held.
    it 'is answered the authentication failure when it arrives after the check' do
      failed_identification
      deliver(following, 'm002')

      expect(answered_exception.attributes.transform_values(&:value))
        .to include('type' => 'rs:AuthenticationExceptionType', 'code' => 'EDM:ERR:0001')
      expect(slot(body_of(submitted.last), 'PreviewLocation')).to be_nil
      expect(PreviewSession.sole).to have_attributes(status: 'answered', identification: 'mismatched',
        first_request: nil, document: nil)
    end

    # Held first, answered by the job the failed check files.
    it 'is answered the authentication failure when it was already held' do
      deliver(following, 'm002')
      perform_enqueued_jobs { failed_identification && AnswerPreviewedRequestJob.perform_later(PreviewSession.sole.id) }

      expect(answered_exception['code']).to eq('EDM:ERR:0001')
      expect(Exchange.sole.status).to eq('failed')
    end

    # Still answered EDM:ERR:0001 past T2: nothing is left to wait for.
    it 'is answered the authentication failure even past T2' do
      failed_identification
      travel(17.minutes) { deliver(following, 'm002') }

      expect(answered_exception['code']).to eq('EDM:ERR:0001')
    end

    # The check failing between the lookup of the address and `hold!`: the
    # lock reloads the row, and the request is answered there and then.
    it 'is answered the authentication failure when the check fails while it is held' do
      stale = PreviewSession.sole
      PreviewSession.find(stale.id).fail_identification!(PreviewSession::MISMATCHED)
      allow(PreviewSession).to receive(:find_by).and_wrap_original do |original, *criteria, **named|
        named.key?(:location) || criteria.first.try(:key?, :location) ? stale : original.call(*criteria, **named)
      end
      deliver(following, 'm002')

      expect(answered_exception['code']).to eq('EDM:ERR:0001')
      expect(PreviewSession.sole.status).to eq('answered')
    end

    it 'is swept by neither T2 nor T3' do
      failed_identification

      travel(41.minutes) { ExpirePreviewSessionsJob.perform_now }
      expect(PreviewSession.sole.status).to eq('failed')
    end
  end

  # OOTS-287: « FR - Test without evidence match (TC18) », for which no
  # document matches any user (chapter 4.9 §1).
  describe 'a type no document matches' do
    def unmatched(flag = 'true', line: :v2_0)
      requested(line) { |body| flagged(body, flag).sub(Fixtures::SERVED_TYPE, Fixtures::UNMATCHED_TYPE) }
    end

    let(:first) { unmatched }
    let(:second_id) { SecureRandom.uuid }
    let(:following) { second(exchange_id: first.exchange_id, request_id: second_id) }

    def recognised_visit
      EvidenceProvision::RecordPreviewVisit.call(preview_session: PreviewSession.sole, location:, identified: true)
    end

    def empty_answer?(envelope)
      answer = body_of(envelope)
      answer.root['status'].end_with?('Success') && answer.xpath('/*/rim:RegistryObjectList/*', RS).empty? &&
        Nokogiri::XML(envelope).xpath('//payload').size == 1
    end

    # CA1: the preview is asked as for a type served, with no document kept.
    it 'sends the user to the preview space, keeping no document' do
      deliver(first, 'm001')

      expect(exception_of(body_of(submitted.sole))['code']).to eq('EDM:ERR:0002')
      expect(slot(body_of(submitted.sole), 'PreviewLocation')).to eq(location)
      expect(PreviewSession.sole).to have_attributes(unmatched: true, document: nil, evidence_id: nil)
    end

    it 'asks for the preview with a PreviewMethod GET on the 1.2 line' do
      deliver(unmatched(line: :v1_2), 'm001')

      expect(slot(body_of(submitted.sole), 'PreviewMethod')).to eq('GET')
    end

    # CA2: step 4 of §2, the empty list at once.
    it 'answers the empty list at once where the request allows no preview' do
      deliver(unmatched('false'), 'm001')

      expect(empty_answer?(submitted.sole)).to be(true)
      expect(PreviewSession.count).to eq(0)
      expect(Exchange.sole.status).to eq('unmatched')
      expect(AuditEvent.where(event_type: 'preview_decided')).to be_empty
    end

    it 'defers the procedure answered later, before saying no document matches' do
      deliver(requested(:v2_0) do |body|
        flagged(body, 'false').sub(Fixtures::SERVED_TYPE, Fixtures::UNMATCHED_TYPE)
          .sub(/(<rim:Slot name="Procedure">.*?<rim:Value>)[^<]*/m, "\\1#{ProcedureCode::BIRTH_REGISTRATION}")
      end, 'm001')

      expect(slot(body_of(submitted.sole), 'ResponseAvailableDateTime')).to be_present
    end

    it 'answers the empty list at once on the 1.2 line too' do
      deliver(unmatched('false', line: :v1_2), 'm001')

      expect(empty_answer?(submitted.sole)).to be(true)
    end

    describe 'the second request' do
      before { deliver(first, 'm001') }

      # CA4: nothing goes while the user has not read the page.
      it 'is held until the user, recognised, has opened the page, then answered the empty list' do
        deliver(following, 'm002')
        expect(submitted.size).to eq(1)

        perform_enqueued_jobs { recognised_visit }

        expect(empty_answer?(submitted.last)).to be(true)
        expect(body_of(submitted.last).root['requestId']).to eq("urn:uuid:#{second_id}")
        expect(Nokogiri::XML(submitted.last).to_s).to include(first.exchange_id, first.conversation_id)
        expect(PreviewSession.sole).to have_attributes(status: 'answered', unmatched: true, first_request: nil)
      end

      it 'is answered on arrival once the user has opened the page' do
        recognised_visit
        deliver(following, 'm002')

        expect(empty_answer?(submitted.last)).to be(true)
        expect(Exchange.sole.status).to eq('unmatched')
      end

      it 'is not answered by a visit of a browser not yet recognised' do
        deliver(following, 'm002')
        perform_enqueued_jobs do
          EvidenceProvision::RecordPreviewVisit.call(preview_session: PreviewSession.sole, location:, identified: false)
        end

        expect(submitted.size).to eq(1)
        expect(PreviewSession.sole.status).to eq('pending')
      end

      # CA2 of OOTS-306: how the preview ended, once, under the exchange the
      # first request opened.
      it 'logs that no document matched, once however often the page is read' do
        deliver(following, 'm002')
        perform_enqueued_jobs { 2.times { recognised_visit } }

        decided = AuditEvent.where(event_type: 'preview_decided')
        expect(decided.pluck(:detail)).to eq([PreviewSession::UNMATCHED])
        expect(decided.sole.exchange_id).to eq(Exchange.sole.exchange_id)
        expect(AuditEvent.where(event_type: 'response_sent').count).to eq(1)
      end

      it 'logs nothing for a page read once the address has expired' do
        travel(17.minutes) { recognised_visit }

        expect(AuditEvent.where(event_type: 'preview_decided')).to be_empty
      end

      it 'logs that no document matched before the second request arrives' do
        recognised_visit

        expect(AuditEvent.where(event_type: 'preview_decided').pluck(:detail)).to eq([PreviewSession::UNMATCHED])
      end

      # CA4 and CA5, and CA4 of OOTS-307: T2 without a visit, the timeout, and
      # still no decision.
      it 'answers the timeout once T2 runs out on a user who never opened the page' do
        deliver(following, 'm002')
        travel(17.minutes) { ExpirePreviewSessionsJob.perform_now }

        expect(exception_of(body_of(submitted.last))['code']).to eq('EDM:ERR:0005')
        expect(AuditEvent.where(event_type: 'error_sent').pluck(:edm_error_code)).to include('EDM:ERR:0005')
        expect(AuditEvent.where(event_type: 'preview_decided')).to be_empty
      end

      it 'refuses a second request arriving past T2' do
        travel(17.minutes) { deliver(following, 'm002') }

        expect(exception_of(body_of(submitted.last))['code']).to eq('EDM:ERR:0005')
      end
    end

    # CA2 of OOTS-306 on the 1.2 line: the status on the exchange the second
    # request opened, the line under the first.
    it 'settles the exchange of the second request and logs under the first on the 1.2 line' do
      deliver(unmatched(line: :v1_2), 'm001')
      first_exchange = Exchange.sole
      deliver(second(line: :v1_2, request_id: second_id), 'm002')
      perform_enqueued_jobs { recognised_visit }

      expect(Exchange.find_by(request_id: "urn:uuid:#{second_id}").status).to eq('unmatched')
      expect(AuditEvent.find_by(event_type: 'preview_decided'))
        .to have_attributes(detail: PreviewSession::UNMATCHED, exchange_id: first_exchange.exchange_id)
    end
  end

  # OOTS-311.
  describe 'the type whose preview waives the re-authentication' do
    def waived(flag, line:)
      requested(line) { |body| flagged(body, flag).sub(Fixtures::SERVED_TYPE, Fixtures::REAUTHENTICATION_WAIVED_TYPE) }
    end

    %i[v2_0 v1_2].each do |line|
      # CA1.
      it "answers the test document at once where the request allows no preview, on the #{line} line" do
        deliver(waived('false', line:), 'm001')

        answer = body_of(submitted.sole)
        expect(answer.root['status']).to end_with('Success')
        expect(slot(answer, 'PreviewLocation')).to be_nil
        expect(attachment_of(submitted.sole)).to start_with('%PDF')
        expect(PreviewSession.count).to eq(0)
      end

      # CA2.
      it "sends the user to the preview space, on the #{line} line" do
        deliver(waived('true', line:), 'm001')

        exception = exception_of(body_of(submitted.sole))
        expect(exception.attributes.transform_values(&:value))
          .to include('code' => 'EDM:ERR:0002', 'severity' => EdmException::PREVIEW_REQUIRED)
        expect(slot(body_of(submitted.sole), 'PreviewLocation')).to eq(location)
      end
    end
  end

  # CA2, CA21 and CA22.
  describe 'the 1.2 line' do
    let(:first) { request_asking_preview(line: :v1_2) }

    before { deliver(first, 'm001') }

    it 'asks for the preview with a PreviewMethod GET' do
      expect(slot(body_of(submitted.sole), 'PreviewMethod')).to eq('GET')
    end

    # CA11 of OOTS-237: the address carries the segment of the line it settles.
    it 'issues the address under the segment of the 1.2 line' do
      expect(slot(body_of(submitted.sole), 'PreviewLocation'))
        .to match(%r{\A#{Settings.oots_france_url}/previsualisation/v1\.2/\h{8}-\h{4}-4\h{3}-[89ab]\h{3}-\h{12}\z})
    end

    it 'recognises the second request by its address, and answers its own identifier' do
      second_id = SecureRandom.uuid
      PreviewSession.sole.decide!(accepted: true)
      deliver(second(line: :v1_2, request_id: second_id), 'm002')

      expect(body_of(submitted.last).root['requestId']).to eq("urn:uuid:#{second_id}")
      expect(Exchange.find_by(request_id: "urn:uuid:#{second_id}").status).to eq('delivered')
    end

    # Held first, decided later: the job recalls the request by its own
    # identifier, the 1.2 header naming no exchange.
    it 'answers the held request once the user decides later' do
      second_id = SecureRandom.uuid
      deliver(second(line: :v1_2, request_id: second_id), 'm002')
      perform_enqueued_jobs do
        EvidenceProvision::RecordPreviewDecision.call(preview_session: PreviewSession.sole, decision: 'accepted')
      end

      expect(body_of(submitted.last).root['requestId']).to eq("urn:uuid:#{second_id}")
      expect(Exchange.find_by(request_id: "urn:uuid:#{second_id}").status).to eq('delivered')
    end

    # CA4 of OOTS-254: the header names no exchange, so every line of the first
    # request goes under the identifier France minted for it, the user's
    # decision included.
    it 'journals the first request, its answer and the decision under the exchange it opened' do
      first_exchange = Exchange.sole
      perform_enqueued_jobs do
        EvidenceProvision::RecordPreviewDecision.call(preview_session: PreviewSession.sole, decision: 'accepted')
      end

      lines = AuditEvent.where(event_type: %w[request_received error_sent preview_decided])
      expect(lines.pluck(:event_type)).to contain_exactly('request_received', 'error_sent', 'preview_decided')
      expect(lines.pluck(:exchange_id)).to all(eq(first_exchange.exchange_id))
    end

    # CA8 of OOTS-254: the second request opens an exchange of its own, and its
    # lines go under it.
    it 'journals the second request under the exchange it opened' do
      first_exchange = Exchange.sole
      second_id = SecureRandom.uuid
      PreviewSession.sole.decide!(accepted: true)
      deliver(second(line: :v1_2, request_id: second_id), 'm002')

      second_exchange = Exchange.find_by(request_id: "urn:uuid:#{second_id}")
      lines = AuditEvent.where(message_id: 'm002').or(AuditEvent.where(request_id: "urn:uuid:#{second_id}"))
      expect(second_exchange).not_to eq(first_exchange)
      expect(lines.pluck(:event_type)).to include('request_received', 'response_sent')
      expect(lines.pluck(:exchange_id)).to all(eq(second_exchange.exchange_id))
    end

    # CA1 of OOTS-307, on the 1.2 line.
    it 'answers the timeout at T2 to a second request held for a link nobody opened' do
      second_id = SecureRandom.uuid
      deliver(second(line: :v1_2, request_id: second_id), 'm002')
      travel(17.minutes) { ExpirePreviewSessionsJob.perform_now }

      answer = body_of(submitted.last)
      expect(exception_of(answer)['code']).to eq('EDM:ERR:0005')
      expect(answer.root['requestId']).to eq("urn:uuid:#{second_id}")
      expect(slot(answer, 'SpecificationIdentifier')).to eq('oots-edm:v1.2')
      expect(slot(answer, 'PreviewLocation')).to be_nil
      expect(Nokogiri::XML(submitted.last).to_s).to include(first.conversation_id)
      expect(Exchange.find_by(request_id: "urn:uuid:#{second_id}").status).to eq('failed')
    end

    it 'refuses a ReturnLocation under R-EDM-REQ-S019' do
      deliver(second(line: :v1_2, slots: preview_slots(location, 'https://portail.example')), 'm002')

      expect(exception_of(body_of(submitted.last))['detail']).to eq('R-EDM-REQ-S019')
    end
  end
end
