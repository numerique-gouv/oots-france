require 'rails_helper'

RSpec.describe IncomingMessage::Process do
  subject(:process) { described_class.call(message_id: 'un-message', gateway:, **collaborators) }

  let(:collaborators) do
    {
      evidence_forwarder: instance_double(EvidenceForwarder),
      requesters: Directories::EvidenceRequesters.new,
      uuid: UuidGenerator.new,
      audit_trail: AuditTrail.new,
    }
  end
  let(:gateway) { instance_double(DomibusClient, retrieve: message) }
  let(:message) { RetrievedMessageParser.new(real_envelope('requete')) }

  before do
    RequesterRegistration.register!(siret: '00000000000002', name: 'Requêteur',
      jwks_url: 'http://localhost:4000/auth/cles_publiques', delivery_url: 'http://localhost:4000/oots/document',
      procedures: { '00' => nil })
  end

  it 'hands an incoming request to the interactor that answers it' do
    allow(EvidenceProvision::Answer).to receive(:call!)

    process

    expect(EvidenceProvision::Answer).to have_received(:call!)
  end

  # Opened here from the body that was parsed here, and asserted on the whole
  # path rather than on a double: what `OpenExchange` reads is the message
  # `Process` retrieved, and nothing else says the two are the same object.
  it 'opens the exchange an incoming request names' do
    allow(EvidenceProvision::Answer).to receive(:call!)

    process

    # Both identifiers, read from a real envelope by the real parser: chapter 4.4
    # keeps them apart, and the fixtures carry two different values, so an
    # assertion on one alone would pass on code that stored the other twice.
    expect(Exchange.sole).to have_attributes(
      exchange_id: message.exchange_id, conversation_id: message.conversation_id, incoming: true,
      procedure_code: '00', country_code: 'FR', evidence_requester_id: '00000000000002',
    )
    expect(message.exchange_id).not_to eq(message.conversation_id)
  end

  # Journalled in `Process`, before the handler: `SettleExchange` returns
  # early on an exchange it never opened, and the trace would go with it.
  it 'journals a response naming an exchange it never opened' do
    allow(gateway).to receive(:retrieve).and_return(RetrievedMessageParser.new(real_envelope('erreurObjetIntrouvable')))

    process

    expect(AuditEvent.last).to have_attributes(event_type: 'error_received', edm_error_code: 'EDM:ERR:0004')
    expect(Exchange.count).to eq(0)
  end

  it 'hands an incoming response to the interactor that settles the exchange' do
    allow(gateway).to receive(:retrieve).and_return(RetrievedMessageParser.new(real_envelope('erreurObjetIntrouvable')))
    allow(IncomingMessage::SettleExchange).to receive(:call!)

    process

    expect(IncomingMessage::SettleExchange).to have_received(:call!)
  end

  # Chapter 3.6.3 §3.6 gives the error of the LCM the action `ExceptionResponse`
  # an evidence exchange answers with too: the service alone tells them apart.
  # The LCM envelope is the captured error with its service and body replaced,
  # so it still names the exchange below.
  describe 'an ExceptionResponse under LifecycleManager and one under QueryManager' do
    let!(:exchange) { create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id) }
    let!(:submission) { create(:lcm_submission) }
    let(:message) { lcm_envelope(lcm_failure(submission.request_id), action: 'ExceptionResponse') }

    it 'settles the submission under LifecycleManager, leaves the exchange alone and journals nothing' do
      expect { process }.not_to(change { exchange.reload.attributes })

      expect(submission.reload).to be_failed
      expect(AuditEvent.count).to eq(0)
    end

    it 'settles the exchange under QueryManager as ever, and leaves the submission alone' do
      allow(gateway).to receive(:retrieve).and_return(RetrievedMessageParser.new(real_envelope('erreurObjetIntrouvable')))

      expect { process }.to(change { exchange.reload.status })

      expect(submission.reload).to be_pending
      expect(LcmResponse.count).to eq(0)
    end
  end

  # `R-EDM-ebMS-017` and `-037` bind whoever emits, so France cannot answer under
  # an identifier a correspondent malformed. What has to survive the refusal is
  # the account of it: the arrival is journalled, the exchange is opened and then
  # settled, and only the emission stops.
  describe 'a request whose ebMS identifiers are not UUIDs' do
    let(:message) do
      envelope_where('requete', "//eb:UserMessage/eb:MessageProperties/eb:Property[@name='ExchangeId']",
        'pas-un-uuid')
    end

    # The gateway double carries no `submit`, so an answer built in spite of the
    # rules fails the example instead of passing unnoticed.
    it 'journals the arrival and the refusal, and settles the exchange unanswered' do
      process

      expect(AuditEvent.order(:id).pluck(:event_type)).to eq(%w[request_received request_refused])
      expect(AuditEvent.last.detail).to include('R-EDM-ebMS-037')
      expect(Exchange.sole).to have_attributes(exchange_id: 'pas-un-uuid', incoming: true, status: 'failed')
    end
  end

  describe 'an action it does not know' do
    let(:message) do
      RetrievedMessageParser.new(real_envelope('requete').sub('ExecuteQueryRequest', 'SomethingElse'))
    end

    # An unknown action must leave a trace. The message has arrived and the
    # gateway has erased it, so a lookup that merely returns nil leaves no log,
    # no answer and no record that anything came at all — the one outcome that
    # teaches nobody anything.
    it 'says so in the log rather than dropping the message silently' do
      allow(Rails.logger).to receive(:error)

      process

      expect(Rails.logger).to have_received(:error).with(/Action ebMS inconnue/)
    end

    it 'does not raise, the message being gone from the gateway anyway' do
      expect { process }.not_to raise_error
    end

    # The application log rotates and is addressed to whoever runs the
    # deployment; this line is addressed to an auditor and lasts twelve months.
    it 'journals the arrival, naming the action and keeping the body' do
      process

      expect(AuditEvent.sole).to have_attributes(
        event_type: 'message_unhandled',
        ebms_action: 'SomethingElse',
        message_id: 'un-message',
        exchange_id: message.exchange_id,
        conversation_id: message.conversation_id,
        regrep_mime_type: RetrievedMessageParser::REGREP,
      )
      expect(AuditEvent.sole.regrep_body).to include('QueryRequest')
    end

    # `sole` above already says it, and this says why it matters: a line
    # claiming a request was received would have the replay check of chapter 4.4
    # turn away the correspondent's next attempt at the same identifier.
    it 'writes no line claiming the message was received' do
      process

      expect(AuditEvent.where(event_type: 'request_received')).to be_empty
    end
  end

  describe 'a message whose body it cannot read' do
    # The header parses — so the exchange is known — and the body does not.
    let(:message) { RetrievedMessageParser.new(real_envelope('erreurObjetIntrouvable')) }

    let!(:exchange) do
      create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id)
    end

    before { allow(message).to receive(:body).and_raise(UnreadableMessageError, 'corps illisible') }

    it 'logs it' do
      allow(Rails.logger).to receive(:error)

      process

      expect(Rails.logger).to have_received(:error).with(/corps illisible/)
    end

    # Left in `sent`, the exchange would stay open for ever on an answer that
    # has already arrived and been discarded.
    it 'marks the exchange waiting on it as failed rather than leaving it hanging' do
      process

      expect(exchange.reload).to have_attributes(status: 'failed')
    end
  end

  # The order this interactor fixes is what lets the two happen at once: `record`
  # runs before the handler, so the line is written with the rule that says what
  # is wrong; the reading raises only when `SettleExchange` asks the body for the
  # request it answers, and the exchange is then abandoned.
  describe 'an error report whose root element is no query response' do
    let(:message) do
      envelope_with_body('erreurObjetIntrouvable') { |body| body.gsub('query:QueryResponse', 'query:QueryRequest') }
    end

    let!(:exchange) { create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id) }

    before { allow(gateway).to receive(:retrieve).and_return(message) }

    it 'names the rule it breaks on the line of its arrival' do
      process

      expect(AuditEvent.last).to have_attributes(event_type: 'error_received', edm_error_code: nil)
      expect(AuditEvent.last.detail).to include('R-EDM-ERR-S001')
    end

    it 'abandons the exchange on no code at all, as it does any message it cannot read' do
      process

      expect(exchange.reload).to have_attributes(status: 'failed', edm_error_code: nil)
    end
  end

  # The other half of the same seam, and the one that travels further: the root
  # is the `query:QueryResponse` chapter 4.5.3 describes, so `request_id` reads
  # and `SettleExchange` gets as far as asking the exception what severity it
  # carries. The rules are named on the arrival all the same, and the exchange
  # is abandoned exactly as the misrooted report is.
  describe 'an error report carrying no exception at all' do
    let(:message) do
      envelope_with_body('erreurObjetIntrouvable') { |body| body.sub(%r{<rs:Exception.*?</rs:Exception>}m, '') }
    end

    let!(:exchange) { create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id) }

    it 'names both rules requiring one on the line of its arrival' do
      process

      expect(AuditEvent.last.detail).to include('R-EDM-ERR-S008', 'R-EDM-ERR-C011')
    end

    it 'abandons the exchange on no code at all' do
      process

      expect(exchange.reload).to have_attributes(status: 'failed', edm_error_code: nil)
    end
  end

  # The seam between the two: `AuditTrail` swallows an unreadable first part so
  # the line survives, and this interactor rescues the same exception to abandon
  # the exchange. The one must not reach the other, or a message whose bytes we
  # merely could not keep would be treated as a message we could not read.
  describe 'a message whose first MIME part cannot be captured' do
    let(:message) { RetrievedMessageParser.new(real_envelope('requete')) }

    before { allow(message).to receive(:first_part).and_raise(UnreadableMessageError, 'partie illisible') }

    it 'journals the arrival without the part, and dispatches all the same' do
      allow(EvidenceProvision::Answer).to receive(:call!)

      process

      expect(AuditEvent.find_by(event_type: 'request_received', exchange_id: message.exchange_id)).to have_attributes(
        regrep_mime_type: nil,
        regrep_body: nil,
        request_id: 'urn:uuid:cdd87e02-2bdc-4ce6-bdc9-79e05adae700',
      )
      expect(Exchange.find_by(exchange_id: message.exchange_id)).to be_present
      expect(EvidenceProvision::Answer).to have_received(:call!)
    end
  end

  # Chapter 4.5.2 §3.3 has a response provide the distributions the requester
  # asked for: one carrying another format only is not handed to the portal,
  # and the exchange ends as it does on any response missing its evidence.
  describe 'a response lacking the format the exchange requested' do
    let(:message) do
      envelope_with_evidence_parts(MimePart.new(mime_type: EvidenceType::PDF, content_id: 'cid:attestation@oots.fr',
        content: "%PDF-1.4\n".b))
    end
    let(:collaborators) { super().merge(evidence_forwarder: instance_double(EvidenceForwarder, deliver: nil)) }
    let!(:exchange) do
      create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id, requested_format: 'application/json')
    end

    it 'hands nothing over and settles the exchange as failed' do
      process

      expect(collaborators[:evidence_forwarder]).not_to have_received(:deliver)
      expect(exchange.reload).to have_attributes(status: 'failed')
    end
  end

  # A list naming evidence the envelope does not carry is a response missing
  # its evidence: unreadable, on either request of an exchange.
  describe 'a response whose list names evidence it does not carry' do
    let(:message) { RetrievedMessageParser.new(without_evidence(real_envelope('reponseAvecPieceJointe'))) }

    let!(:conversation) do
      create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id)
    end

    it 'settles the exchange as a failure, under no code' do
      process

      expect(conversation.reload).to have_attributes(status: 'failed', edm_error_code: nil)
    end

    context 'when it answers a confirmed preview' do
      let!(:conversation) { create(:exchange, :with_request_basis, :preview_confirmed, exchange_id: message.exchange_id) }

      it 'settles the exchange as a failure, and not as the user declining' do
        process

        expect(conversation.reload).to have_attributes(status: 'failed', edm_error_code: nil)
      end
    end
  end

  # Chapter 4.8 §3.2: « the information included in the evidence response, with
  # the exception of the evidence itself, must be logged » — and there is none.
  describe 'a response saying that no evidence matches' do
    let(:message) { response_matching_nothing }

    let!(:conversation) do
      create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id)
    end

    it 'settles the exchange as unmatched' do
      process

      expect(conversation.reload).to have_attributes(status: 'unmatched', edm_error_code: nil)
    end

    it 'journals the response it received, naming no evidence and no subject' do
      process

      expect(AuditEvent.sole).to have_attributes(
        event_type: 'response_received', message_id: 'un-message', request_id: message.body.request_id,
        response_id: message.body.response_id, requesting_authority_id: be_present,
        providing_authority_id: be_present, regrep_body: be_present,
        evidence_identifier: nil, evidence_content_id: nil, evidence_subject: nil,
      )
    end
  end

  # There is nothing to fall back on here: the identifier the gateway gave us
  # is its own, and only the message it refuses to hand over would have named
  # the exchange. Which is why the sweep exists — and why the line the journal
  # keeps is worth what its `message_id` opens in the console's *Message Log*.
  describe 'a message whose envelope cannot be read at all' do
    before { allow(gateway).to receive(:retrieve).and_raise(UnreadableMessageError, 'enveloppe illisible') }

    it 'logs it, and does not raise' do
      allow(Rails.logger).to receive(:error)

      expect { process }.not_to raise_error
      expect(Rails.logger).to have_received(:error).with(/enveloppe illisible/)
    end

    it 'journals the identifier the gateway gave, and the reason nothing else could be read' do
      process

      expect(AuditEvent.sole).to have_attributes(
        event_type: 'message_unreadable', message_id: 'un-message', detail: 'enveloppe illisible',
        exchange_id: nil, ebms_action: nil, regrep_body: nil,
      )
    end

    # A gateway that answered nothing erased nothing: the message is still
    # pending and the sweep will come back for it, so a line saying it was lost
    # would be false.
    it 'writes no line when the gateway did not answer at all' do
      allow(gateway).to receive(:retrieve).and_raise(Faraday::ConnectionFailed, 'connexion refusée')

      expect { process }.to raise_error(Faraday::ConnectionFailed)
      expect(AuditEvent.count).to eq(0)
    end
  end

  describe 'a message that names its exchange but cannot be seen through' do
    let(:message) { RetrievedMessageParser.new(real_envelope('reponseAvecPieceJointe')) }

    let!(:exchange) do
      create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id)
    end

    # RG11 of OOTS-357: a delivery the requester's address refuses is not a
    # failure of the exchange — the evidence is held for the requester to
    # withdraw, and nothing surfaces.
    describe 'a delivery the requester\'s address refuses' do
      before do
        allow(collaborators[:evidence_forwarder]).to receive(:deliver)
          .and_raise(Faraday::ConnectionFailed, 'connexion refusée')
      end

      it 'holds the evidence and settles the exchange delivered' do
        expect { process }.not_to raise_error
        expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: be_present)
        expect(HeldEvidence.where(exchange:)).to exist
      end
    end

    # OOTS-370, CA1 and CA2: the real forwarder, so that what is counted is
    # what its connection does.
    describe 'a delivery a passing failure interrupts' do
      let(:collaborators) { super().merge(evidence_forwarder: EvidenceForwarder.new) }
      let(:address) { %r{\Ahttp://localhost:4000} }

      it 'tries again a delivery that timed out, and settles the exchange delivered' do
        stub_request(:post, address).to_raise(Net::ReadTimeout).then.to_return(status: 201)

        process

        expect(a_request(:post, address)).to have_been_made.twice
        expect(exchange.reload).to have_attributes(status: 'delivered')
      end

      # OOTS-357, RG11: the attempts made, the evidence is held for the
      # requester to withdraw.
      it 'gives up after three refused connections, and holds the evidence' do
        stub_request(:post, address).to_raise(Errno::ECONNREFUSED)

        expect { process }.not_to raise_error
        expect(a_request(:post, address)).to have_been_made.times(3)
        expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: be_present)
      end
    end

    # CA14 and CA15 of OOTS-401: a registration whose delivery host, public when
    # it was registered, resolves to an internal address when the response
    # arrives.
    describe 'a delivery whose host has turned internal' do
      let(:collaborators) do
        super().merge(evidence_forwarder: EvidenceForwarder.new,
          requesters: Directories::EvidenceRequesters.new)
      end

      before do
        allow(Settings).to receive(:oots_france_url).and_return('https://oots.example.fr')
        allow(PublicHost).to receive(:addresses).with('mairie.example').and_return(['93.184.215.14'])
        RequesterRegistration.withdraw(exchange.evidence_requester_id)
        RequesterRegistration.register!(siret: exchange.evidence_requester_id, name: 'Mairie de test',
          jwks_url: 'https://mairie.example/cles', delivery_url: 'https://mairie.example/reception?jeton=secret',
          procedures: { '00' => nil })
        allow(PublicHost).to receive(:addresses).with('mairie.example').and_return(['10.0.0.5'])
        allow(Rails.logger).to receive(:error)
      end

      it 'posts nothing, holds the evidence and settles the exchange delivered' do
        expect { process }.not_to raise_error
        expect(a_request(:post, /mairie\.example/)).not_to have_been_made
        expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: be_present)
        expect(HeldEvidence.where(exchange:)).to exist
      end

      it 'logs the refusal under the exchange, naming the host and neither the path nor the query' do
        process

        expect(Rails.logger).to have_received(:error).with(
          a_string_including(exchange.exchange_id, "l'hôte de l'adresse de réception, mairie.example, est interne")
            .and(satisfy { |line| line.exclude?('/reception') && line.exclude?('jeton=') }),
        )
      end
    end

    # `EbmsError` serves the synchronous path, where the controller turns it
    # into a 422 for the caller at fault. Nothing catches it in a job, so
    # unless this path settles the exchange itself it stays in `sent` for
    # ever. Ours to fix, not the correspondent's: the entry is missing from the
    # directory the environment carries, and no retry conjures it back.
    #
    # The example asserts both halves together: split in two, the half that
    # re-raises passes whether the rescue is there or not.
    describe 'an answer whose requester the directory no longer holds' do
      before { RequesterRegistration.withdraw('00000000000002') }

      it 'settles the exchange, and still lets the failure surface' do
        expect { process }.to raise_error(EvidenceRequesterNotFound)
        expect(exchange.reload).to have_attributes(status: 'failed')
      end
    end
  end

  # The worker now refuses to start on an incomplete configuration, so what is
  # left here is a variable only the path that reads it discovers missing. The
  # message is gone by then — `retrieveMessage` erased it from the gateway — so
  # the exchange this side opened for it has to be settled rather than left in
  # `IN_PROGRESS`, where the expiry sweep would write it an `EDM:ERR:0005` and
  # impute to the correspondent a failure that is ours.
  describe 'a request this installation is not configured to answer' do
    before do
      allow(EvidenceProvision::Answer).to receive(:call!)
        .and_raise(ConfigurationError, 'IDENTIFIANT_EXPEDITEUR_DOMIBUS manque')
    end

    # Asserted together for the reason the two failures above are: the half that
    # re-raises passes just as well on a clause someone deleted.
    it 'settles the exchange under no EDM code, and still lets the failure surface' do
      expect { process }.to raise_error(ConfigurationError)

      # No code: the description is the only place saying whose the failure is,
      # and `fr.yml` carries why the exchange gets none.
      expect(Exchange.sole).to have_attributes(
        status: 'failed',
        edm_error_code: nil,
        error_description: a_string_including(
          I18n.t('interactors.abandons_exchange.invalid_configuration'),
        ),
      )
    end
  end

  # The reason travels as a symbol. The branches that give one are exercised
  # above, but never for the wording their reason resolves to: nothing else
  # would notice a missing one.
  it 'says every reason it abandons an exchange for' do
    expect_said(AbandonsExchange::REASONS.values.map { |reason| "interactors.abandons_exchange.#{reason}" })
  end

  # RG15 of OOTS-200. A 1.2 header carries no `ExchangeId` — `R-EDM-ebMS-037` is
  # a rule of 2.0.1 alone — and an exchange still needs a name here: the console,
  # the journal and the expiry sweep all go by it. France mints one for itself
  # and emits it nowhere.
  describe 'a request arriving on the 1.2 line' do
    let(:message) { earlier_line_envelope }

    before { allow(EvidenceProvision::Answer).to receive(:call!) }

    # CA18. The refusal `R-EDM-ebMS-019` earns a 2.0 request that names no
    # exchange does not reach this one.
    it 'opens an exchange under an identifier of its own, and refuses nothing' do
      process

      expect(Exchange.sole).to have_attributes(
        conversation_id: message.conversation_id, incoming: true, status: 'pending',
        specification: EdmSpecification::V1_2, request_id: message.body.request_id,
      )
      expect(Exchange.sole.exchange_id).to match(Exchange::UUID)
      expect(AuditEvent.where(event_type: 'request_refused')).to be_empty
    end

    # CA19. The fallback sweep can bring back a message the push notification has
    # already delivered, and the minted identifier is a new one each time: what
    # recognises the repeat is the identifier of the request itself.
    it 'opens one exchange for a request delivered twice' do
      process

      expect { described_class.call(message_id: 'un-message', gateway:, **collaborators) }
        .not_to change(Exchange, :count)
    end
  end

  # CA20. `R-EDM-ERR-C025` lets an exception response omit its `requestId` where
  # its type is `rs:InvalidRequestExceptionType`, and a 1.2 header names no
  # exchange either: what is left to go on is the conversation, and chapter 4.7
  # v1.2.3 §2.5 ties it to a user's session rather than to one exchange — so it
  # correlates only where the conversation holds a single exchange underway.
  describe 'an error arriving on the 1.2 line with no request identifier' do
    let(:message) do
      earlier_line_envelope('erreurObjetIntrouvable') do |body|
        body.sub(/ requestId="[^"]*"/, '')
      end
    end

    it 'settles the one exchange its conversation still has underway' do
      exchange = create(:exchange, :with_request_basis, :sent, :legacy_line, conversation_id: message.conversation_id)

      process

      expect(exchange.reload).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0004')
    end

    it 'settles none where the conversation holds two' do
      waiting = Array.new(2) { create(:exchange, :with_request_basis, :sent, conversation_id: message.conversation_id) }

      process

      expect(waiting.map { |exchange| exchange.reload.status }).to all(eq('sent'))
    end
  end

  # CA14 of OOTS-200. Chapter 4.7 §2.6.2 has request and response of one
  # exchange share a version, and `R-EDM-RESP-C002` fixes a different literal on
  # each line: a response is therefore held to the line its own request was
  # written in, and not to the one it announces of itself.
  describe 'a response judged against the version its request was written in' do
    let(:message) { earlier_line_response { |body| body.sub('oots-edm:v1.2', 'oots-edm:v1.0') } }

    before { allow(collaborators[:evidence_forwarder]).to receive(:deliver) }

    it 'journals R-EDM-RESP-C002 against the literal of the 1.2 line' do
      create(:exchange, :with_request_basis, :sent, :legacy_line, conversation_id: message.conversation_id,
        request_id: message.body.request_id)

      process

      expect(AuditEvent.find_by(event_type: 'response_received').detail)
        .to include('R-EDM-RESP-C002', 'oots-edm:v1.0', 'oots-edm:v1.2')
    end

    # What CA14 does not say and RG16 requires: a correspondent answering in the
    # newer line a request written in the older one has broken the same rule, and
    # judging the response by what it announces of itself would let that pass.
    describe 'when the correspondent answers on the other line' do
      let(:message) { RetrievedMessageParser.new(real_envelope('reponseAvecPieceJointe')) }

      it 'journals R-EDM-RESP-C002 all the same' do
        create(:exchange, :with_request_basis, :sent, :legacy_line, exchange_id: message.exchange_id,
          conversation_id: message.conversation_id, request_id: message.body.request_id)

        process

        expect(AuditEvent.find_by(event_type: 'response_received').detail)
          .to include('R-EDM-RESP-C002', 'oots-edm:v2.0', 'oots-edm:v1.2')
      end
    end
  end

  # OOTS-254. A 1.2 header names no exchange, and France mints an identifier for
  # the one it holds: every line written of a message correlated to an exchange,
  # or of a request that opened one, goes under that exchange's identifier, so
  # that the console joins the line to its exchange and its conversation.
  describe 'the lines of an exchange conducted on the 1.2 line' do
    include ActiveSupport::Testing::TimeHelpers

    let(:gateway) { gateway_accepting_submissions(retrieve: message) }
    # For a type France serves (`ServedEvidenceType`), so that an answer goes
    # back and is journalled.
    let(:message) { earlier_line_envelope { |body| asking_for_a_served_type(body) } }

    before { travel_to(Time.zone.parse('2026-08-11T09:22:22.000Z')) }

    def line(event_type) = AuditEvent.find_by!(event_type:)

    # CA1.
    it 'journals the request and the answer under the identifier France minted' do
      process

      exchange = Exchange.sole
      expect(exchange).to have_attributes(incoming: true, exchange_id: match(Exchange::UUID))
      %w[request_received response_sent].each do |event_type|
        expect(line(event_type)).to have_attributes(exchange_id: exchange.exchange_id,
          conversation_id: message.conversation_id)
      end
    end

    # CA2.
    describe 'a request France refuses with an exception response' do
      let(:message) { earlier_line_envelope { |body| body.sub('value="00"', 'value="T3"') } }

      it 'journals the refusal under the identifier France minted, and fails the exchange' do
        process

        expect(line('error_sent').exchange_id).to eq(Exchange.sole.exchange_id)
        expect(Exchange.sole.status).to eq('failed')
      end
    end

    # CA2.
    describe 'a request whose requester no answer could name' do
      let(:message) { earlier_line_envelope { |body| body.sub('EAS:0009', 'EAS:9999') } }

      it 'journals the refusal under the identifier France minted' do
        process

        expect(line('request_refused').exchange_id).to eq(Exchange.sole.exchange_id)
        expect(AuditEvent.order(:id).pluck(:event_type)).to eq(%w[request_received request_refused])
        expect(Exchange.sole.status).to eq('failed')
      end
    end

    # CA3.
    describe 'an answer the gateway would not take' do
      before { allow(gateway).to receive(:submit).and_raise(connection_refused) }

      it 'journals it under the identifier France minted' do
        expect { process }.to raise_error(Faraday::ConnectionFailed)

        expect(line('answer_not_sent').exchange_id).to eq(Exchange.sole.exchange_id)
      end
    end

    # OOTS-390, CA9: the exchange is settled whatever the line says, and what
    # reaches GoodJob is what reached it before.
    describe 'an answer whose taking by the gateway is unknown' do
      it 'fails the exchange and lets an answer too late surface' do
        fail_submissions(gateway) { it.to_raise(Net::ReadTimeout) }

        expect { process }.to raise_error(Faraday::TimeoutError)

        expect(line('answer_outcome_unknown').exchange_id).to eq(Exchange.sole.exchange_id)
        expect(Exchange.sole.status).to eq('failed')
      end

      it 'fails the exchange and gives up on an answer it cannot read' do
        fail_submissions(gateway) { it.to_return(body: 'pas une enveloppe <') }

        expect { process }.not_to raise_error

        expect(line('answer_outcome_unknown').exchange_id).to eq(Exchange.sole.exchange_id)
        expect(Exchange.sole.status).to eq('failed')
      end
    end

    describe 'an answer the gateway refuses with a fault' do
      before { refuse_submissions(gateway) }

      it 'journals and settles it on the cause the fault gives' do
        expect { process }.to raise_error(SubmissionRefused)

        expect(line('answer_not_sent').detail).to include(*refusal_cause)
        expect(Exchange.sole.error_description).to include("L'échange a échoué", *refusal_cause)
        expect(Exchange.sole.error_description).not_to include('status 500')
      end
    end

    # CA7: no conversation, nothing to open a row under, and no identifier to
    # journal either line under — the arrival first, the refusal after it.
    describe 'a request carrying no conversation' do
      let(:message) { envelope_without_conversation(earlier_line_envelope) }

      it 'opens nothing and journals both lines under no exchange' do
        process

        expect(Exchange.count).to eq(0)
        expect(AuditEvent.order(:id).pluck(:event_type, :exchange_id))
          .to eq([['request_received', nil], ['request_refused', nil]])
      end
    end

    # CA8: the demonstration loops through a single gateway, and the request
    # France sent comes back to it as a request received.
    describe 'a request coming back on an exchange France sent' do
      let!(:sent) do
        create(:exchange, :with_request_basis, :sent, :legacy_line, conversation_id: message.conversation_id,
          request_id: message.body.request_id)
      end

      it 'opens no second exchange, and journals under the one it sent' do
        process

        expect(Exchange.sole).to eq(sent)
        %w[request_received response_sent].each do |event_type|
          expect(line(event_type).exchange_id).to eq(sent.exchange_id)
        end
      end
    end

    # CA8.
    it 'journals a request delivered twice under the exchange of the first' do
      process
      described_class.call(message_id: 'un-autre-message', gateway:, **collaborators)

      expect(Exchange.count).to eq(1)
      expect(AuditEvent.pluck(:exchange_id)).to all(eq(Exchange.sole.exchange_id))
      expect(AuditEvent.where(event_type: 'request_received').count).to eq(2)
      # Chapter 4.4: the repeat is refused, and not answered a second time.
      expect(AuditEvent.where(event_type: 'response_sent').count).to eq(1)
      expect(AuditEvent.find_by!(event_type: 'error_sent').detail).to eq(EvidenceProvision::ChooseAnswer::REPLAYED_IDENTIFIER)
    end

    # CA6.
    describe 'a response correlated by the request it answers' do
      let(:message) { earlier_line_response }
      let!(:sent) do
        create(:exchange, :with_request_basis, :sent, :legacy_line, conversation_id: message.conversation_id,
          request_id: message.body.request_id)
      end

      before { allow(collaborators[:evidence_forwarder]).to receive(:deliver) }

      it 'journals its arrival under the exchange France sent, as its delivery' do
        process

        expect(line('response_received').exchange_id).to eq(sent.exchange_id)
        expect(line('evidence_delivered').exchange_id).to eq(sent.exchange_id)
      end
    end

    # CA6: on the loop through a single gateway, France's own answer comes back
    # to the exchange it received, already settled, and is refused there.
    describe 'a response coming back on an exchange France received' do
      let(:message) { earlier_line_response }
      let!(:received) do
        create(:exchange, :received, :legacy_line, :delivered, conversation_id: message.conversation_id,
          request_id: message.body.request_id)
      end

      it 'journals its arrival and its refusal under the exchange France received' do
        process

        expect(line('response_received').exchange_id).to eq(received.exchange_id)
        expect(line('response_refused').exchange_id).to eq(received.exchange_id)
      end
    end

    # CA6.
    describe 'an error correlated by its conversation alone' do
      let(:message) do
        earlier_line_envelope('erreurObjetIntrouvable') { |body| body.sub(/ requestId="[^"]*"/, '') }
      end

      it 'journals its arrival under the one exchange the conversation has underway' do
        sent = create(:exchange, :with_request_basis, :sent, :legacy_line, conversation_id: message.conversation_id)

        process

        expect(line('error_received').exchange_id).to eq(sent.exchange_id)
      end
    end

    # CA6.
    describe 'a response correlated to no exchange' do
      let(:message) { earlier_line_response }

      it 'keeps what its header named, which is nothing' do
        process

        expect(line('response_received').exchange_id).to be_nil
      end
    end
  end

  # CA5 and CA7 of OOTS-254, on the 2.0 line.
  describe 'the lines of an exchange conducted on the 2.0 line' do
    it 'journals the arrival under the exchange identifier the header names' do
      allow(EvidenceProvision::Answer).to receive(:call!)

      process

      expect(AuditEvent.find_by!(event_type: 'request_received').exchange_id)
        .to eq(message.exchange_id).and eq(Exchange.sole.exchange_id)
    end

    # The message is erased by the time the exchange is opened, so a failure to
    # open it must not take the arrival line with it.
    it 'journals the arrival when the exchange cannot be opened' do
      allow(Exchange).to receive(:find_or_create_by!).and_raise(ActiveRecord::RecordNotUnique)

      expect { process }.to raise_error(ActiveRecord::RecordNotUnique)
      expect(AuditEvent.sole).to have_attributes(event_type: 'request_received', exchange_id: message.exchange_id)
    end

    describe 'a request carrying no exchange identifier' do
      let(:message) do
        envelope_without('requete', "//eb:UserMessage/eb:MessageProperties/eb:Property[@name='ExchangeId']")
      end

      it 'opens nothing and journals both lines under no exchange' do
        process

        expect(Exchange.count).to eq(0)
        expect(AuditEvent.order(:id).pluck(:event_type, :exchange_id))
          .to eq([['request_received', nil], ['request_refused', nil]])
      end
    end
  end

  def envelope_without_conversation(message)
    document = Nokogiri::XML(message.raw)
    document.xpath('//eb:UserMessage/eb:CollaborationInfo/eb:ConversationId', OotsNamespaces::NAMESPACES)
      .each(&:remove)
    RetrievedMessageParser.new(document.to_xml)
  end
end
