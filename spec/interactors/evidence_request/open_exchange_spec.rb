require 'rails_helper'

RSpec.describe EvidenceRequest::OpenExchange do
  subject(:open_exchange) { open_one }

  let(:requester) { build(:evidence_requester) }
  let(:uuid) { Oots::SequentialUuids.new }

  let(:provider) { build(:evidence_provider) }

  def open_one(conversation_id: nil, reference: nil, requester: self.requester, fake_france_connect: nil)
    described_class.call(
      requester:, procedure_code: ProcedureCode::SYSTEM_CHECK, country_code: 'DE', uuid:, conversation_id:, reference:,
      fake_france_connect:,
      requirement: build(:requirement), provider:, recipient: provider.access_point,
      data_service: build(:data_service), evidence_type: build(:evidence_type), preview_possible: true,
    )
  end

  # The identifier the message will travel under is the one the row carries:
  # that is the only thing tying a notification back to the exchange it answers.
  # Asserted against the literal the injected generator yields, because looking
  # the row up by its own attribute would hold true of any persisted row and
  # would say nothing about who minted the value.
  it 'records the exchange under the identifier the message will carry' do
    expect(open_exchange.exchange.exchange_id).to eq('1a2b3c4d-0000-4000-8000-000000000000')
  end

  # The requester is what the answer must be handed back to, and the worker that
  # receives it has nothing else to go on.
  it 'records which requester the answer goes back to' do
    expect(open_exchange.exchange)
      .to have_attributes(evidence_requester_id: requester.id, procedure_code: ProcedureCode::SYSTEM_CHECK,
        country_code: 'DE')
  end

  # Kept with the exchange, to be handed back with the delivery and in its
  # state: the token that opened the exchange is the one that names it.
  it 'keeps the reference the token gave' do
    expect(open_one(reference: 'dossier-42').exchange.reload.reference).to eq('dossier-42')
  end

  it 'keeps no reference when the token gave none' do
    expect(open_exchange.exchange.reload.reference).to be_nil
  end

  # CA2 and RG2 of OOTS-438: the demonstration procedure alone is believed.
  describe 'the fake FranceConnect+ the token names' do
    let(:demonstration) { build(:evidence_requester, id: Demo::Entrance::PUBLIC.requester_id) }

    it 'is kept under a registration of the demonstration' do
      opened = open_one(requester: demonstration, fake_france_connect: true).exchange.reload

      expect(opened.fake_france_connect).to be(true)
    end

    it 'is ignored under any other registration' do
      expect(open_one(fake_france_connect: true).exchange.reload.fake_france_connect).to be(false)
    end

    it 'is not kept where the token does not name it' do
      expect(open_one(requester: demonstration).exchange.reload.fake_france_connect).to be(false)
    end
  end

  # Chapter 4.9 §2 step 12: should a correspondent ask for a preview, the
  # second request repeats this one, subject aside.
  it 'keeps what a second request would repeat' do
    expect(open_exchange.exchange.reload.request_basis)
      .to have_attributes(preview_possible: true, recipient: have_attributes(id: provider.access_point.id))
  end

  # `pending` and not merely unsettled: `sent` is unsettled too, and marking an
  # exchange sent before it has been submitted would pass any weaker assertion.
  # It is `SendToGateway` that moves it on, once the gateway has accepted it.
  it 'leaves it waiting for an answer' do
    expect(open_exchange.exchange).to have_attributes(status: 'pending', settled_at: nil)
  end

  # Opening settles no version — `EvidenceRequest::ChooseSpecification` does,
  # from what the access point announces — and the column must say so rather
  # than answer the preferred one. Asserted here because this is the only place
  # that omits the attribute entirely: a default restored on the column would
  # read as an exchange conducted in 2.0 before anything had been chosen, and
  # every other spec of this path passes `nil` explicitly, which no default
  # would override.
  it 'settles no EDM version, which is not its business' do
    expect(open_exchange.exchange.specification).to be_nil
    expect(open_exchange.exchange.reload.specification).to be_nil
  end

  # Chapter 4.4: a conversation « identifies a single uniquely authenticated
  # user » and « MAY span multiple actions, procedures, and evidence exchanges
  # within one user session », where an exchange is one round trip. So a portal
  # leading one user through two requests says so, and gets two exchanges under
  # one conversation.
  describe 'the conversation the exchange belongs to' do
    it 'gathers under one conversation the successive requests of one user' do
      first = open_one(conversation_id: '5fe50e16-d6b8-4005-b5ec-0ab097f34448').exchange
      second = open_one(conversation_id: '5fe50e16-d6b8-4005-b5ec-0ab097f34448').exchange

      expect(second.conversation_id).to eq(first.conversation_id)
      expect(second.exchange_id).not_to eq(first.exchange_id)
    end

    # « Assignment MAY be performed by the Procedure Portal or by the
    # Intermediary Platform »: this application is the latter, and a caller with
    # no session of its own leaves it to say so.
    it 'mints one when the caller names none' do
      expect(open_exchange.exchange.conversation_id).to be_present
    end

    # Two callers naming nothing are two users, and nothing may gather them.
    it 'gives a conversation of its own to each request that names none' do
      expect(open_one.exchange.conversation_id).not_to eq(open_one.exchange.conversation_id)
    end
  end
end
