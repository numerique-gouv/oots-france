require 'rails_helper'

RSpec.describe IncomingMessage::SettleExchange do
  include ActiveSupport::Testing::TimeHelpers

  subject(:settle) do
    described_class.call(message:, exchange: correlated(message), evidence_forwarder:, requesters:,
      audit_trail: AuditTrail.new)
  end

  let(:evidence_forwarder) { instance_double(EvidenceForwarder, deliver: nil) }
  # The requester a context registers otherwise, or this one.
  let(:requesters) do
    RequesterRegistration.exists?(siret: '00000000000002') || RequesterRegistration.register!(
      siret: '00000000000002', name: 'Requêteur',
      jwks_url: 'http://localhost:4000/auth/cles_publiques', delivery_url: 'http://localhost:4000/oots/document',
      procedures: { '00' => nil }
    )
    Directories::EvidenceRequesters.new
  end
  let(:message) { RetrievedMessageParser.new(real_envelope('reponseAvecPieceJointe')) }
  let!(:exchange) { create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id) }

  # Chapter 4.4: « An Online Procedure Portal MUST NOT process responses that
  # use request identifiers of previous requests to which it already received a
  # response. » Neither refusal answers the correspondent — the TDD open no
  # error path back from a portal to a provider.
  describe 'what it refuses to process' do
    context 'when the exchange has already been answered' do
      before { exchange.delivered! }

      # Not merely « does not settle twice »: `deliver` hands the evidence over
      # before it marks the exchange delivered, so a duplicate not turned away
      # here reaches the French service provider a second time.
      it 'does not hand the evidence over again' do
        settle

        expect(evidence_forwarder).not_to have_received(:deliver)
      end
    end

    context 'when the response carries an identifier that is not ours' do
      before { exchange.update!(request_id: 'urn:uuid:00000000-0000-4000-8000-000000000000') }

      it 'does not hand the evidence over' do
        settle

        expect(evidence_forwarder).not_to have_received(:deliver)
      end

      # Left pending on purpose: the message was not ours to begin with, and
      # failing the exchange would rob the genuine answer of the exchange it
      # still has to reach.
      it 'leaves the exchange waiting for the answer it did ask for' do
        settle

        expect(exchange.reload).to have_attributes(status: 'sent')
      end
    end

    # The guard sits above the branch on the ebMS action, so an error response is
    # turned away on the same two grounds as one carrying evidence. Moving it
    # down into `deliver` would look like a simplification and would silently
    # stop refusing duplicate error responses.
    context 'when a duplicate error response arrives on a settled exchange' do
      let(:message) { RetrievedMessageParser.new(real_envelope('erreurObjetIntrouvable')) }

      before { exchange.delivered! }

      it 'leaves the outcome the exchange already reached' do
        settle

        expect(exchange.reload).to have_attributes(status: 'delivered', edm_error_code: nil)
      end
    end

    # Nothing goes back to the correspondent, so the journal is the only place
    # the decision can be read afterwards — an exchange left waiting has to be
    # accountable for.
    it 'journals what the response was turned away for' do
      exchange.update!(request_id: 'urn:uuid:00000000-0000-4000-8000-000000000000')

      settle

      expect(AuditEvent.last).to have_attributes(
        event_type: 'response_refused',
        exchange_id: exchange.exchange_id,
        detail: 'foreign_request',
      )
    end

    # An identifier we never recorded is not a different one: exchanges opened
    # before the column existed carry none.
    context 'when the exchange records no request identifier' do
      it 'delivers, rather than refusing what it cannot compare' do
        settle

        expect(evidence_forwarder).to have_received(:deliver)
      end
    end

    context 'when the response echoes the identifier the request carried' do
      before { exchange.update!(request_id: message.body.request_id) }

      it 'delivers' do
        settle

        expect(evidence_forwarder).to have_received(:deliver)
      end
    end
  end

  # An expiry is a guess that no answer will come, and this one did. Chapter 4.4
  # forbids processing a response to a request « to which it already received a
  # response » — an exchange the sweep gave up on received none, so this answer
  # is the first, however late.
  describe 'an answer arriving after the sweep gave the exchange up' do
    let(:message) { RetrievedMessageParser.new(real_envelope('reponseAvecPieceJointe')) }

    before { exchange.expire! }

    it 'hands the evidence over all the same' do
      settle

      expect(evidence_forwarder).to have_received(:deliver)
    end

    it 'records the delivery, overruling the presumption' do
      settle

      expect(exchange.reload).to have_attributes(status: 'delivered', edm_error_code: nil)
    end
  end

  # The correspondent corrected its access point within the gateway's retries,
  # received the request, and answered it.
  describe 'an answer arriving after the access point refused the request' do
    let(:refusal) { DeliveryError.new(code: 'EBMS_0003', detail: 'No matching party found') }

    before { exchange.refused_by_access_point!(refusal) }

    it 'hands the evidence over, overruling the presumption' do
      settle

      expect(evidence_forwarder).to have_received(:deliver)
      expect(exchange.reload).to have_attributes(status: 'delivered', error_description: nil, presumed_at: nil)
    end
  end

  describe 'an answer arriving after the gateway gave the request up' do
    before { exchange.undelivered!(nil) }

    it 'is refused as an answer to a settled exchange' do
      settle

      expect(evidence_forwarder).not_to have_received(:deliver)
      expect(exchange.reload.status).to eq('failed')
      expect(AuditEvent.last).to have_attributes(event_type: 'response_refused', detail: 'already_settled')
    end
  end

  describe 'an answer carrying evidence' do
    # Resolved from the directory, which is what carries the address the
    # forwarder posts to: an identifier alone would deliver the evidence
    # nowhere.
    it 'hands it to the requester that asked' do
      settle

      expect(evidence_forwarder).to have_received(:deliver)
        .with(have_attributes(mime_type: EvidenceType::PDF, content: start_with('%PDF')),
          have_attributes(id: '00000000000002', delivery_url: 'http://localhost:4000/oots/document'), exchange)
    end

    it 'records the exchange as delivered' do
      settle

      expect(exchange.reload).to have_attributes(status: 'delivered')
    end

    # What became of the evidence is the last thing chapter 4.8 asks a requester
    # to log, and one of the two events no ebMS message stands for — the other
    # being the refusal this application opposes before the gateway.
    it 'journals the delivery, with the fingerprint of what was handed over' do
      settle

      expect(AuditEvent.last).to have_attributes(
        event_type: 'evidence_delivered',
        exchange_id: exchange.exchange_id,
        country_code: exchange.country_code,
        evidence_digest: Digest::SHA256.hexdigest(message.evidence(EvidenceType::PDF).content),
        # Pinned to a literal rather than read off `message.evidence(EvidenceType::PDF)`: taken
        # from the very call under test, it would prove the value travelled and
        # not that it is right. This is the `href` the fixture declares.
        evidence_content_id: 'cid:802edbd4-fdfb-4345-84bd-0b7f17549075@pdf.oots.fr',
      )
    end
  end

  # Chapter 4.7 §5 gives each `RegistryObject` its own MIME part, and chapter
  # 4.5.2 §3.3 has a response provide the distributions « requested by the
  # EvidenceRequester »: the portal is handed the part of the format the
  # exchange asked for, whatever that format, and that part alone.
  describe 'an answer in the format the exchange requested' do
    let(:json) { MimePart.new(mime_type: 'application/json', content_id: 'cid:statut@oots.fr', content: '{"inscrit":true}') }
    let(:pdf) { MimePart.new(mime_type: EvidenceType::PDF, content_id: 'cid:attestation@oots.fr', content: "%PDF-1.4\n".b) }
    let!(:exchange) do
      create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id, requested_format: 'application/json')
    end

    context 'when the response carries that format alone' do
      let(:message) { envelope_with_evidence_parts(json) }

      it 'hands over the bytes of that part, under its type' do
        settle

        expect(evidence_forwarder).to have_received(:deliver)
          .with(have_attributes(mime_type: 'application/json', content: '{"inscrit":true}'), anything, exchange)
        expect(exchange.reload).to have_attributes(status: 'delivered')
      end

      it 'journals the delivery of that part' do
        settle

        expect(AuditEvent.last).to have_attributes(
          event_type: 'evidence_delivered', evidence_mime_type: 'application/json',
          evidence_content_id: 'cid:statut@oots.fr', evidence_digest: Digest::SHA256.hexdigest('{"inscrit":true}'),
        )
      end
    end

    context 'when the response carries a PDF beside it' do
      let(:message) { envelope_with_evidence_parts(pdf, json) }

      it 'hands over the part of the requested format alone' do
        settle

        expect(evidence_forwarder).to have_received(:deliver).once
          .with(have_attributes(mime_type: 'application/json'), anything, exchange)
      end
    end

    context 'when the exchange requested the PDF of that same response' do
      let(:message) { envelope_with_evidence_parts(pdf, json) }
      let!(:exchange) { create(:exchange, :with_request_basis, :sent, exchange_id: message.exchange_id) }

      it 'hands over the PDF alone' do
        settle

        expect(evidence_forwarder).to have_received(:deliver).once
          .with(have_attributes(mime_type: EvidenceType::PDF, content: "%PDF-1.4\n".b), anything, exchange)
      end
    end

    context 'when the response lacks the requested format' do
      let(:message) { envelope_with_evidence_parts(pdf) }

      it 'hands nothing over, and raises for the exchange to be given up' do
        expect { settle }.to raise_error(UnreadableMessageError, %r{application/json})

        expect(evidence_forwarder).not_to have_received(:deliver)
      end
    end
  end

  # Chapter 4.5.2: a status of `Unavailable` announces the evidence for later
  # and carries none. It is an answer, not a failure — and not the tort the
  # missing PDF payload used to make it, an exchange settled « illisible » and
  # closed to the request that would have retrieved the document.
  describe 'an answer announcing the evidence for later' do
    let(:message) { RetrievedMessageParser.new(built_envelope('reponseDifferee')) }

    it 'records the date the correspondent announced' do
      settle

      expect(exchange.reload).to have_attributes(
        status: 'deferred',
        response_available_at: Time.zone.parse('2026-08-07T10:00:00Z'),
      )
    end

    it 'does not read the exchange as a failure' do
      settle

      expect(exchange.reload).to have_attributes(edm_error_code: nil, error_description: nil)
    end

    it 'hands nothing over, there being nothing to hand over' do
      settle

      expect(evidence_forwarder).not_to have_received(:deliver)
    end

    # The reservation exists to keep two workers from handing the same document
    # over twice. Taking it for an answer that hands nothing over would leave it
    # standing on an exchange no delivery is coming to.
    it 'reserves no delivery' do
      settle

      expect(exchange.reload.delivering_at).to be_nil
    end

    # Chapter 4.4 again: the announcement is the response this request received,
    # so the document arrives on a new Evidence Request, never on this one. The
    # guard that turns it away is `already_settled`, which `processable?` reads
    # before it ever compares the two request identifiers.
    it 'turns away the evidence when it arrives on the exchange the announcement settled' do
      exchange.update!(request_id: message.body.request_id)
      settle

      arriving = RetrievedMessageParser.new(real_envelope('reponseAvecPieceJointe'))
      described_class.call(message: arriving, exchange: correlated(arriving),
        evidence_forwarder:, requesters:, audit_trail: AuditTrail.new)

      expect(evidence_forwarder).not_to have_received(:deliver)
      expect(AuditEvent.last).to have_attributes(event_type: 'response_refused', detail: 'already_settled')
    end

    # `R-EDM-RESP-S045` makes the slot mandatory, and a correspondent that omits
    # it has still not failed: the exchange ends announced, with no date to show.
    context 'when the announcement names no readable date' do
      let(:message) do
        document = Nokogiri::XML(built_envelope('reponseDifferee'))
        value = document.xpath('//payload/value').first
        value.content = Base64.strict_encode64(
          Base64.decode64(value.text).sub(%r{<rim:Slot name="ResponseAvailableDateTime">.*?</rim:Slot>}m, ''),
        )

        RetrievedMessageParser.new(document.to_xml)
      end

      it 'settles the exchange all the same' do
        settle

        expect(exchange.reload).to have_attributes(status: 'deferred', response_available_at: nil)
      end
    end
  end

  describe 'a refusal' do
    let(:message) { RetrievedMessageParser.new(real_envelope('erreurObjetIntrouvable')) }

    it 'records the EDM code, which is what the caller can act on' do
      settle

      expect(exchange.reload).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0004')
    end

    # The likeliest of the late answers: a correspondent that says at last it
    # holds nothing. The caller is owed the code it was told, not the one this
    # side guessed while waiting for it.
    context 'when it arrives after the sweep gave the exchange up' do
      before { exchange.expire! }

      it 'records what the correspondent said, in place of the guess' do
        settle

        expect(exchange.reload).to have_attributes(edm_error_code: 'EDM:ERR:0004', presumed_at: nil)
      end
    end
  end

  describe 'a request for a preview' do
    let(:message) { RetrievedMessageParser.new(built_envelope('erreurAutorisationRequise')) }

    # Not a failure: an instruction to send the user somewhere before asking
    # again. This is where chapter 4.9 will resume from.
    it 'records where to send the user' do
      settle

      expect(exchange.reload).to have_attributes(
        status: 'preview_required',
        preview_location: 'https://previsualisation.example.si/espace?jeton=abc',
      )
    end
  end

  # Chapter 4.9 on the side that asks, once the portal has confirmed and the
  # second request has gone.
  describe 'an answer to the second request of a preview' do
    let!(:exchange) do
      create(:exchange, :with_request_basis, :preview_confirmed, exchange_id: message.exchange_id)
    end

    it 'hands the evidence over, as the first would have' do
      settle

      expect(evidence_forwarder).to have_received(:deliver)
      expect(exchange.reload).to have_attributes(status: 'delivered')
    end

    # Chapter 4.9 §1: the user used nothing, and the response says so with an
    # empty registry object list.
    context 'when it carries nothing' do
      let(:message) { response_matching_nothing }

      it 'records that the user declined, handing nothing over' do
        settle

        expect(evidence_forwarder).not_to have_received(:deliver)
        expect(exchange.reload).to have_attributes(status: 'declined', edm_error_code: nil)
      end
    end

    # A list naming an object the envelope does not carry is a response missing
    # its evidence, on this request as on the first: no decision reads from it.
    context 'when its list names evidence the envelope does not carry' do
      let(:message) { RetrievedMessageParser.new(without_evidence(real_envelope('reponseAvecPieceJointe'))) }

      it 'does not read it as a decision' do
        expect { settle }.to raise_error(UnreadableMessageError)
        expect(exchange.reload.status).not_to eq('declined')
      end
    end

    # Chapter 1 §7.3: no preview is offered in the second flow, so an
    # authorisation error there ends the exchange.
    context 'when it is another request for a preview' do
      let(:message) { RetrievedMessageParser.new(built_envelope('erreurAutorisationRequise')) }

      it 'records a failure under the code received' do
        settle

        expect(exchange.reload).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0002')
      end
    end
  end

  # A list naming an object the envelope does not carry: the evidence is
  # missing, which is not the provider saying that none matches.
  it 'reads an answer missing the evidence its list names as unreadable' do
    missing = RetrievedMessageParser.new(without_evidence(real_envelope('reponseAvecPieceJointe')))

    expect {
      described_class.call(message: missing, exchange: correlated(missing), evidence_forwarder:, requesters:,
        audit_trail: AuditTrail.new)
    }.to raise_error(UnreadableMessageError)
    expect(exchange.reload.status).to eq('sent')
  end

  # Chapter 4.9 §2, step 4: a provider that knows no evidence matches answers
  # an empty list at once, « independent of the value of the
  # "PossibilityForPreview" flag ».
  describe 'an answer to the first request matching nothing' do
    {
      'its top-level list empty' => -> { response_matching_nothing },
      'the nested list of its package empty' => -> { response_matching_nothing(emptied: :package) },
    }.each do |shape, build|
      context "with #{shape}" do
        let(:message) { instance_exec(&build) }

        it 'settles the exchange as unmatched, handing nothing over' do
          settle

          expect(evidence_forwarder).not_to have_received(:deliver)
          expect(exchange.reload).to have_attributes(status: 'unmatched', edm_error_code: nil,
            error_description: nil)
        end
      end
    end

    context 'when the sweep had presumed the exchange lost' do
      let(:message) { response_matching_nothing }

      before { exchange.expire! }

      it 'settles it as unmatched, the answer refuting the presumption' do
        expect(exchange.reload.edm_error_code).to eq('EDM:ERR:0005')

        settle

        expect(exchange.reload).to have_attributes(status: 'unmatched', edm_error_code: nil, presumed_at: nil)
      end
    end

    context 'when the exchange already reached that outcome' do
      let(:message) { response_matching_nothing }
      let!(:exchange) { create(:exchange, :with_request_basis, :unmatched, exchange_id: message.exchange_id) }

      it 'turns a second answer away, and leaves the outcome as it was' do
        expect { settle }.to change { AuditEvent.where(event_type: 'response_refused').count }.by(1)
        expect(exchange.reload.status).to eq('unmatched')
      end
    end

    context 'when it arrives on the 1.2 line' do
      let(:message) { earlier_line_response_matching_nothing }
      let!(:exchange) do
        create(:exchange, :with_request_basis, :sent, :legacy_line, conversation_id: message.conversation_id,
          request_id: message.body.request_id)
      end

      it 'settles the exchange as unmatched' do
        settle

        expect(exchange.reload.status).to eq('unmatched')
      end
    end
  end

  describe 'what a request for a preview records beside the address' do
    let(:message) do
      RetrievedMessageParser.new(with_preview_slots(
        [%(<rim:Slot name="PreviewDescription"><rim:SlotValue xsi:type="rim:InternationalStringValueType"><rim:Value>),
         %(<rim:LocalizedString xml:lang="EN" value="Check"/><rim:LocalizedString xml:lang="FR" value="Vérifiez"/>),
         %(</rim:Value></rim:SlotValue></rim:Slot>),
         %(<rim:Slot name="PreviewMethod"><rim:SlotValue xsi:type="rim:StringValueType"><rim:Value>GET</rim:Value></rim:SlotValue></rim:Slot>)].join,
      ))
    end

    it 'keeps the description and the method for the confirmation to come' do
      settle

      expect(exchange.reload).to have_attributes(
        preview_descriptions: [{ 'language' => 'EN', 'text' => 'Check' }, { 'language' => 'FR', 'text' => 'Vérifiez' }],
        preview_method: 'GET',
      )
    end
  end

  # An address whose scheme we do not accept is no address at all: a
  # correspondent asking for a preview without saying where has failed the
  # exchange, and sending the user to a link of its choosing is not an option.
  describe 'a preview at an address it will not follow' do
    let(:message) do
      RetrievedMessageParser.new(hostile_preview('javascript:alert(document.domain)'))
    end

    it 'records a failure rather than a link' do
      settle

      expect(exchange.reload).to have_attributes(status: 'failed', preview_location: nil)
    end
  end

  # Two responses for one exchange — two ebMS messages, so the destructive read
  # of `retrieveMessage` turns neither away. `processable?` cannot decide
  # between them: both read the row before either writes, and the handover is a
  # POST nothing takes back.
  describe 'a second response arriving while the first is being handed over' do
    # The counter is what bounds the recursion: the second pass is refused
    # before it reaches the forwarder, and were it not, the example would fail
    # on the count rather than run away.
    before do
      arrivals = 0

      allow(evidence_forwarder).to receive(:deliver) do
        arrivals += 1
        if arrivals == 1
          described_class.call(message:, exchange: correlated(message), evidence_forwarder:, requesters:,
            audit_trail: AuditTrail.new)
        end
      end
    end

    it 'hands the evidence over once' do
      settle

      expect(evidence_forwarder).to have_received(:deliver).once
    end

    # Article 17 answers for what was handed over, so two lines for one
    # handover misstate the exchange as plainly as two handovers would.
    it 'records one delivery and the refusal of the other response' do
      settle

      expect(AuditEvent.where(exchange_id: exchange.exchange_id).pluck(:event_type, :detail))
        .to contain_exactly(%w[response_refused already_delivering], ['evidence_delivered', nil])
    end

    it 'settles the exchange as delivered' do
      settle

      expect(exchange.reload).to have_attributes(status: 'delivered')
    end
  end

  # The race above always ends with the winner delivering. This one is the
  # exchange whose winner never comes back — the reservation stands, and the
  # loser must still be turned away rather than hand the evidence over.
  context 'when another worker holds the reservation' do
    before { Exchange.find(exchange.id).claim_delivery! }

    it 'does not hand the evidence over' do
      settle

      expect(evidence_forwarder).not_to have_received(:deliver)
    end

    it 'leaves the exchange for the worker that took it' do
      settle

      expect(exchange.reload).to have_attributes(status: 'sent')
    end
  end

  # The reservation is deliberately one-way: giving it back would let a later
  # response re-enter a delivery whose outcome nobody knows.
  it 'keeps the reservation when the handover fails' do
    allow(evidence_forwarder).to receive(:deliver).and_raise(Faraday::ConnectionFailed, 'connexion refusée')

    settle

    expect(exchange.reload.delivering_at).to be_present
  end

  # OOTS-357: evidence France holds for the requester to withdraw; OOTS-394:
  # and for twenty-four hours in every case.
  describe 'the evidence held' do
    let(:evidence) { message.evidence(exchange.requested_format) }

    # CA7 and CA11 of OOTS-394.
    context 'when the requester declares a delivery address' do
      it 'pushes the evidence, holds it encrypted as reached, and journals the delivery' do
        freeze_time do
          settle

          expect(evidence_forwarder).to have_received(:deliver)
          expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: 24.hours.from_now)
          expect(HeldEvidence.sole).to have_attributes(part: evidence, reached_requester_at: Time.current)
        end
        expect(AuditEvent.where(event_type: 'evidence_delivered').count).to eq(1)
      end
    end

    # CA3, RG3.
    context 'when the requester declares none' do
      before do
        RequesterRegistration.register!(siret: '00000000000002', name: 'Mairie', jwks_url: 'https://mairie.example/cles',
          procedures: { '00' => nil })
      end

      it 'pushes nothing, and holds the evidence encrypted' do
        freeze_time do
          settle

          expect(evidence_forwarder).not_to have_received(:deliver)
          expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: 24.hours.from_now)
        end

        held = HeldEvidence.sole
        expect(held.part).to eq(evidence)
        expect(held.read_attribute_before_type_cast(:content)).not_to include(Base64.strict_encode64(evidence.content))
      end

      # Settled otherwise since it was read: nothing holds the evidence, and the
      # journal says it was turned away.
      it 'journals the evidence turned away when the exchange no longer takes a delivery' do
        found = correlated(message)
        allow(found).to receive(:claim_delivery!).and_wrap_original do |claim|
          Exchange.where(id: found.id).update_all(status: 'declined')
          claim.call
        end

        described_class.call(message:, exchange: found, evidence_forwarder:, requesters:, audit_trail: AuditTrail.new)

        expect(HeldEvidence.count).to eq(0)
        expect(AuditEvent.where(event_type: 'response_refused').pluck(:detail)).to eq(%w[settled_meanwhile])
      end

      # RG9: the line is written at the withdrawal, not at the arrival.
      it 'journals no delivery' do
        settle

        expect(AuditEvent.where(event_type: 'evidence_delivered')).not_to exist
      end
    end

    # CA11, RG11: once the forwarder has made its attempts, the evidence is
    # held as though no address had been declared, and never pushed again.
    {
      'answers 500' => Faraday::ServerError.new('500'),
      'cannot be reached' => Faraday::ConnectionFailed.new('connexion refusée'),
    }.each do |what, error|
      context "when the delivery address #{what}" do
        before { allow(evidence_forwarder).to receive(:deliver).and_raise(error) }

        it 'holds the evidence, not reached, and settles the exchange delivered' do
          settle

          expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: be_present)
          expect(HeldEvidence.sole).to have_attributes(part: evidence, reached_requester_at: nil)
          expect(evidence_forwarder).to have_received(:deliver).once
        end

        it 'says so to the application log, and journals no delivery' do
          allow(Rails.logger).to receive(:error)

          settle

          expect(Rails.logger).to have_received(:error).with(include(exchange.exchange_id))
          expect(AuditEvent.where(event_type: 'evidence_delivered')).not_to exist
        end
      end
    end

    # OOTS-404: the forwarder itself, against an address that answers, so that
    # what a status is worth is read where it is decided.
    context 'when the delivery address answers through the forwarder' do
      let(:evidence_forwarder) { EvidenceForwarder.new }
      let(:delivery) { %r{\Ahttp://localhost:4000} }

      # CA1, CA2, CA4, CA5.
      it 'holds the evidence of a delivery answered 302, without trying again or following' do
        stub_request(:post, delivery).to_return(status: 302, headers: { 'Location' => 'https://ailleurs.example/' })
        allow(Rails.logger).to receive(:error)

        settle

        expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: be_present)
        expect(HeldEvidence.sole.part).to eq(evidence)
        expect(a_request(:post, delivery)).to have_been_made.once
        expect(a_request(:any, /ailleurs\.example/)).not_to have_been_made
        expect(AuditEvent.where(event_type: 'evidence_delivered')).not_to exist
        expect(Rails.logger).to have_received(:error)
          .with(start_with("Remise du justificatif de l'échange").and(include(exchange.exchange_id, '302')))
      end

      # CA3.
      [301, 303, 304, 307, 308].each do |status|
        it "holds the evidence of a delivery answered #{status}" do
          stub_request(:post, delivery).to_return(status:)

          settle

          expect(exchange.reload.evidence_held_until).to be_present
          expect(HeldEvidence.sole.part).to eq(evidence)
          expect(a_request(:post, delivery)).to have_been_made.once
          expect(AuditEvent.where(event_type: 'evidence_delivered')).not_to exist
        end
      end

      # OOTS-394 CA7: the evidence pushed is held too.
      it 'holds the evidence of a delivery answered 204 as reached, and journals it delivered' do
        stub_request(:post, delivery).to_return(status: 204)

        settle

        expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: be_present)
        expect(HeldEvidence.sole.reached_requester_at).to be_present
        expect(AuditEvent.where(event_type: 'evidence_delivered').count).to eq(1)
      end

      # OOTS-403: what the service provider puts in the path or the query of
      # its address is its own, and may be a secret.
      context 'when the delivery address carries a secret' do
        let(:delivery) { 'https://mairie.example/oots/depot?cle=s3cr3t' }

        before do
          RequesterRegistration.register!(siret: '00000000000002', name: 'Mairie', jwks_url: 'https://mairie.example/cles',
            delivery_url: delivery, procedures: { '00' => nil })
          allow(Rails.logger).to receive(:error)
          allow(Kernel).to receive(:sleep)
        end

        # CA1, CA2.
        [500, 503].each do |status|
          it "logs a delivery answered #{status} by the host and the status, never the address" do
            stub_request(:post, %r{\Ahttps://mairie\.example/oots/depot}).to_return(status:)

            settle

            expect(Rails.logger).to have_received(:error).with(
              start_with("Remise du justificatif de l'échange")
                .and(include(exchange.exchange_id, "l'adresse de réception, sur mairie.example, a répondu #{status}"))
                .and(satisfy { |line| line.exclude?('/oots/depot') && line.exclude?('s3cr3t') }),
            )
          end
        end
      end
    end
  end

  # `processable?` lets a presumed exchange through, so two late responses both
  # reach the handover, and the reservation is the whole of what keeps the
  # evidence from going over twice.
  context 'when the sweep had already given the exchange up' do
    before do
      exchange.update_columns(created_at: ResponseDeadline::REQUESTER.ago - 1.day)
      exchange.expire!

      arrivals = 0

      allow(evidence_forwarder).to receive(:deliver) do
        arrivals += 1
        if arrivals == 1
          described_class.call(message:, exchange: correlated(message), evidence_forwarder:, requesters:,
            audit_trail: AuditTrail.new)
        end
      end
    end

    it 'hands the evidence over once' do
      settle

      expect(evidence_forwarder).to have_received(:deliver).once
    end

    it 'settles the exchange as delivered, the answer refuting the presumption' do
      settle

      expect(exchange.reload).to have_attributes(status: 'delivered', presumed_at: nil)
    end
  end

  # The reason travels as a symbol. The branches that give one are exercised
  # above, but never for the wording it resolves to: nothing else would notice a
  # missing one.
  it 'says every reason it turns a response away for' do
    refused = File.read('app/interactors/incoming_message/settle_exchange.rb')
      .scan(/refuse\(exchange, :(\w+)\)/).flatten.uniq

    expect_said(refused.map { |reason| "interactors.incoming_message.settle_exchange.#{reason}" })
  end

  # A notification for an exchange we never opened: a message meant for someone
  # else, or one that outlived its exchange. Recorded, not raised — there is
  # nobody to report it to.
  it 'does not fail on an exchange it does not know' do
    Exchange.delete_all

    expect { settle }.not_to raise_error
  end

  def with_preview_slots(slots)
    document = Nokogiri::XML(built_envelope('erreurAutorisationRequise'))
    value = document.xpath('//payload/value').first
    body = Base64.decode64(value.text).sub('<rim:Slot name="Timestamp">', "#{slots}<rim:Slot name=\"Timestamp\">")
    value.content = Base64.strict_encode64(body)

    document.to_xml
  end

  def hostile_preview(location)
    document = Nokogiri::XML(built_envelope('erreurAutorisationRequise'))
    value = document.xpath('//payload/value').first
    body = Base64.decode64(value.text).sub(/(<rim:Slot name="PreviewLocation">.*?<rim:Value>)[^<]*/m, "\\1#{location}")
    value.content = Base64.strict_encode64(body)

    document.to_xml
  end
  # CA13 of OOTS-200. A message of the 1.2 line names no exchange in its header,
  # so what ties this answer to the request France sent is the identifier it
  # echoes back — and the exchange reads afterwards as any other does.
  describe 'an answer arriving on the 1.2 line' do
    let(:message) { earlier_line_response }
    let!(:exchange) do
      create(:exchange, :with_request_basis, :sent, :legacy_line, conversation_id: message.conversation_id,
        request_id: message.body.request_id)
    end

    it 'finds the exchange it settles by the identifier of the request' do
      settle

      expect(evidence_forwarder).to have_received(:deliver)
      expect(exchange.reload).to have_attributes(status: 'delivered', specification: EdmSpecification::V1_2)
    end

    # The metadata sits on the object of the list itself on that line, so what
    # the journal keeps of the answer is read from where it actually is.
    it 'journals the evidence the answer described' do
      settle

      expect(AuditEvent.last).to have_attributes(event_type: 'evidence_delivered')
      expect(message.body.evidence_identifier).to be_present
      expect(message.body.evidence_subject).to be_a(NaturalPerson)
    end
  end
end
