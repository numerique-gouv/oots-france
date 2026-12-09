require 'rails_helper'

RSpec.describe EvidenceRequest::SendToGateway do
  include OotsNamespaces

  subject(:send_to_gateway) { described_class.call(gateway:, exchange:, **fetch_arguments) }

  let(:gateway) { gateway_accepting_submissions }
  let(:exchange) { create(:exchange) }

  let(:fetch_arguments) do
    {
      requester: build(:evidence_requester),
      provider: build(:evidence_provider, identifier: build(:ebms_identity, id: 'DE73524311')),
      recipient: build(:access_point, :foreign),
      beneficiary: build(:natural_person, eidas_identifier: 'FR/DE/123123123'),
      evidence_type: build(:evidence_type),
      requirement: build(:requirement),
      data_service: build(:data_service),
      procedure_code: ProcedureCode::DIPLOMA_RECOGNITION,
      preview_possible: false,
      uuid: Oots::SequentialUuids.new,
      audit_trail: AuditTrail.new,
    }
  end

  def submitted = Nokogiri::XML(gateway_envelope)

  # The first MIME part as the gateway was handed it, forced back to UTF-8:
  # base64 decodes to bytes, and what the journal holds is text.
  def carried_part = Base64.strict_decode64(submitted.at_xpath('//payload/value').text).force_encoding(Encoding::UTF_8)

  # Chapter 4.4 keeps the two apart, and so does the header: the conversation
  # in `eb:CollaborationInfo`, where `R-EDM-ebMS-017` puts it, and the exchange
  # in the `ExchangeId` property named by `R-EDM-ebMS-019`. Both are the ones
  # the row was opened under, so the answer can find it.
  it 'submits a request, under the exchange and the conversation the answer will name' do
    send_to_gateway

    expect(action_of(submitted)).to eq(EbmsAction::EXECUTE_QUERY_REQUEST)
    expect(conversation_of(submitted)).to eq(exchange.conversation_id)
    expect(property_of(submitted, 'ExchangeId')).to eq(exchange.exchange_id)
  end

  # Chapter 4.4 correlates a response to its request by this identifier, and
  # kept nowhere it could never be compared: `SettleExchange` reads it back
  # to tell our answer from a message that is not ours.
  it 'records on the exchange the request identifier it sent' do
    send_to_gateway

    expect(exchange.reload.request_id).to eq(request_id_of(submitted))
  end

  # Before the submission, and not after: the answer can come back before
  # `submit` has returned, and a response arriving first would find nothing to
  # compare itself against.
  it 'records it before handing anything to the gateway' do
    allow(gateway).to receive(:submit) do
      expect(exchange.reload.request_id).to be_present
      instance_double(SubmittedMessageParser, message_id: 'message-passerelle')
    end

    send_to_gateway
  end

  # What the gateway's notifications on that message will name.
  it 'remembers what the gateway called the request' do
    send_to_gateway

    expect(exchange.reload.request_message_id).to eq(GatewayStubs::SUBMITTED_MESSAGE_ID)
  end

  # The submission is addressed to the party the PMode declares, while the
  # corners of the four-corner model are the requester and the provider
  # themselves. Confusing the two produces a message the gateway routes nowhere.
  it 'addresses it to the access point, on behalf of the requester' do
    send_to_gateway

    expect(recipient_of(submitted)).to eq('AP_DE_01')
    expect(property_of(submitted, 'finalRecipient')).to eq('DE73524311')
    expect(property_of(submitted, 'originalSender')).to eq(fetch_arguments[:requester].id)
  end

  # Chapter 4.7 pairs the DSD's `AccessService/Identifier` with the PMode party
  # and its `schemeID` with that party's type: the two travel together, and a
  # gateway that announces itself under a name its PMode does not declare has
  # its message refused. Nothing else in the suite renders the sender the
  # environment configures — the builders' specs all pass one explicitly. The
  # two values expected below are the ones `spec/support/test_environment.rb`
  # posts, travelling here through `Settings` and `AccessPoint.sender`.
  it 'announces itself under the identity the configuration gives the gateway' do
    send_to_gateway

    expect(sender_of(submitted)).to eq('AP_FR_01')
    expect(sender_scheme_of(submitted)).to eq('urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR')
  end

  # The identifier the gateway gives the message it accepted is the only route
  # back to the `ds:SignedInfo` it signed, which is how chapter 4.8 reconstitutes
  # non-repudiation: dropping it would leave the log unable to prove anything.
  it 'journals the request, under the name the gateway gave it' do
    send_to_gateway

    expect(AuditEvent.last).to have_attributes(
      event_type: 'request_sent',
      exchange_id: exchange.exchange_id,
      message_id: 'message-passerelle',
      request_id: start_with('urn:uuid:'),
      requesting_authority_id: '00000000000002',
      providing_authority_id: 'DE73524311',
      country_code: exchange.country_code,
      evidence_subject_key: 'dupont|sophie|1965-11-25',
    )
  end

  # Article 17(1) logs every request transmitted, and the EDM bounds no name.
  describe 'for a beneficiary whose name is too long to index' do
    let(:family_name) { unindexable_name }

    before { fetch_arguments[:beneficiary] = build(:natural_person, family_name:) }

    it 'succeeds, and journals the request with its whole subject and no key' do
      expect(send_to_gateway).to be_a_success

      expect(AuditEvent.last).to have_attributes(
        event_type: 'request_sent',
        evidence_subject: include(family_name),
        evidence_subject_key: nil,
      )
    end

    it 'submits the name whole' do
      send_to_gateway

      family_name_sent = Nokogiri::XML(carried_part).at_xpath('//sdg:FamilyName', OotsNamespaces::NAMESPACES).text

      expect(family_name_sent).to eq(family_name)
    end
  end

  # Chapter 4.8 asks the request flow for « MIME type and full content of first
  # MIME part », in the first of its two tables. Compared against what
  # the gateway was actually handed, so the log cannot hold a second rendering
  # that merely resembles the message that went out.
  it 'journals the very first MIME part it submitted' do
    send_to_gateway

    expect(AuditEvent.last).to have_attributes(
      regrep_mime_type: 'application/x-ebrs+xml',
      regrep_body: carried_part,
    )
  end

  it 'journals the very ebMS header it submitted' do
    send_to_gateway

    message_id = submitted.at_xpath('//eb:MessageId', OotsNamespaces::NAMESPACES).text

    expect(AuditEvent.last.ebms_header).to start_with('<eb:Messaging').and include(message_id)
  end

  it 'records that the exchange is now waiting on the correspondent' do
    send_to_gateway

    expect(exchange.reload).to have_attributes(status: 'sent')
  end

  # Left in `pending`, the exchange would stay open on an answer nobody is
  # coming back with: nothing was sent, so nothing will ever settle it.
  describe 'a gateway that refuses the submission' do
    before { allow(gateway).to receive(:submit).and_raise(Faraday::ConnectionFailed, 'connexion refusée') }

    it 'settles the exchange as failed rather than leaving it hanging' do
      send_to_gateway

      expect(exchange.reload).to have_attributes(status: 'failed', error_description: /connexion refusée/)
    end

    # 502 and not 422: the caller is told the failure is upstream of them,
    # which is what the key carries.
    it 'reports it as a gateway refusal' do
      expect(send_to_gateway).to be_failure
      expect(send_to_gateway.error).to include(key: :gateway_refused, errors: ['connexion refusée'])
    end
  end

  describe 'a gateway that refuses the submission with a fault' do
    before { refuse_submissions(gateway) }

    it 'settles the exchange on the cause the fault gives, and reports it' do
      expect(send_to_gateway.error).to include(key: :gateway_refused)
      expect(send_to_gateway.error[:errors].sole).to include(*refusal_cause)
      expect(exchange.reload.error_description).to include(*refusal_cause)
      expect(exchange.error_description).not_to include('status 500')
    end
  end

  # The gateway can answer 200 with a body we cannot read. From the caller's
  # point of view that is the same problem — the gateway — and not a fault of
  # theirs, so it must not escape as an unhandled error.
  describe 'a gateway answering something unreadable' do
    before { allow(gateway).to receive(:submit).and_raise(UnreadableMessageError, 'Enveloppe SOAP illisible.') }

    it 'reports it as a gateway refusal too, rather than raising' do
      expect(send_to_gateway).to be_failure
      expect(send_to_gateway.error).to include(key: :gateway_refused)
      expect(exchange.reload).to have_attributes(status: 'failed')
    end
  end

  # An unusable requester rather than a stubbed builder: the `validate!` calls
  # sit in the private methods `evidence_request.xml.erb` interpolates, so only
  # the real render reaches them. A double raising `ConfigurationError` would
  # prove nothing of the path the code takes.
  describe 'a requester whose identity no message can carry' do
    include ActiveSupport::Testing::TimeHelpers

    let(:fetch_arguments) do
      super().merge(requester: EvidenceRequester.new(id: '00000000000002', type_id: '  '))
    end

    it 'settles the exchange as failed rather than leaving it to the expiry sweep' do
      send_to_gateway

      expect(exchange.reload.status).to eq('failed')
    end

    # The description is the only thing left to say whose failure it is, chapter
    # 4.5.3 having no code for this one — hence both halves asserted.
    it "records no EDM code, and says the failure is this deployment's" do
      send_to_gateway

      expect(exchange.reload).to have_attributes(
        edm_error_code: nil,
        error_description: a_string_matching(/cette installation/).and(a_string_including('Le requêteur')),
      )
    end

    it 'fails the interactor rather than raising' do
      expect(send_to_gateway).to be_failure
      expect(send_to_gateway.error).to include(key: :invalid_configuration)
    end

    # Settled here and not left hanging, the sweep of chapter 4.4 no longer has
    # anything to requalify: the exchange is already out of `IN_PROGRESS`.
    it 'leaves the expiry sweep nothing to requalify' do
      send_to_gateway

      travel_to(ResponseDeadline::REQUESTER.from_now + 1.second) do
        expect(Exchange.expired).not_to include(exchange)

        ExpireExchangesJob.perform_now

        expect(exchange.reload).to have_attributes(status: 'failed', edm_error_code: nil)
      end
    end
  end

  # The gateway has accepted the message by the time the journal is written, so
  # abandoning the exchange here would deny an answer that is genuinely coming:
  # `SettleExchange` refuses a settled exchange as `already_settled`. Hence the
  # rescue on `submit` rather than on the whole of `call`.
  describe 'a failure raised after the gateway has accepted the message' do
    let(:fetch_arguments) { super().merge(audit_trail: failing_audit_trail) }

    let(:failing_audit_trail) do
      instance_double(AuditTrail).tap do |trail|
        allow(trail).to receive(:request_sent).and_raise(ConfigurationError, 'journal impossible')
      end
    end

    it 'leaves the exchange sent rather than abandoning it' do
      expect { send_to_gateway }.to raise_error(ConfigurationError)

      expect(exchange.reload.status).to eq('sent')
    end
  end

  def gateway_envelope
    expect(gateway).to have_received(:submit) { |envelope| return envelope }
  end

  # Read with the parsers' own reader, not a copy of it: one prefix spelled
  # differently here from there is a spec that passes against a message the
  # application cannot read.
  def action_of(document) = text_at(document, '//eb:Action')

  def conversation_of(document) = text_at(document, '//eb:ConversationId')

  def recipient_of(document) = text_at(document, '//eb:To/eb:PartyId')

  def sender_of(document) = text_at(document, '//eb:From/eb:PartyId')

  def sender_scheme_of(document) = attribute(at(document, '//eb:From/eb:PartyId'), 'type')

  def property_of(document, name) = text_at(document, "//eb:Property[@name=\"#{name}\"]")

  def request_id_of(document)
    at(document, '//payload/value')
      .then { |value| Nokogiri::XML(Base64.decode64(value.text)) }
      .then { |body| attribute(body.root, 'id') }
  end
end
