require 'rails_helper'

RSpec.describe Demo::RequestEvidence do
  subject(:result) do
    described_class.call(identity:, journey:, requirement_uuid:, country_code: 'FI', requester_id: '00000000000004',
      evidence_request_client: client, token_writer:)
  end

  let(:identity) { Demo::UserIdentity.new(family_name: 'Sørensen') }
  let(:journey) do
    Demo::Journey.new(id: 'un-parcours', conversation_id: 'une-conversation', subject: 'un-pseudonyme',
      specification: EdmSpecification::V1_2, procedure_code: 'U1')
  end
  let(:requirement_uuid) { '00000000-0000-0000-0000-000000000000' }
  let(:token_writer) { instance_double(Demo::BeneficiaryTokenWriter, call: 'un-jeton-chiffré') }
  let(:client) { instance_double(Demo::EvidenceRequestClient, fetch: answer) }
  let(:answer) do
    Demo::ContractAnswer.new(status: 202, payload: { 'echange' => 'un-échange', 'conversation' => 'une-conversation' })
  end

  # Step 16 of chapter 1 §10.1: the member state is the one the user picked on
  # the card, and nothing here decides it. The requester is the one of the
  # entrance the click was made on, which the caller names.
  it 'asks under the procedure of the journey, in the member state the card named, as the requester it is given' do
    result

    expect(token_writer).to have_received(:call).with(identity, requester_id: '00000000000004')
    expect(client).to have_received(:fetch).with(
      hash_including(token: 'un-jeton-chiffré', procedure_code: 'U1', country_code: 'FI'),
    )
    expect(Demo::Request.sole.procedure_code).to eq('U1')
  end

  # The line the journey plays, which a French procedure would not name: the
  # demonstration has one screen per line.
  it 'asks in the line of the journey, and registers it' do
    result

    expect(client).to have_received(:fetch).with(hash_including(specification: 'oots-edm:v1.2'))
    expect(Demo::Request.sole.specification).to eq(EdmSpecification::V1_2)
  end

  # RG5 of OOTS-263: the type the card named, chosen by the user where the
  # country publishes several, is the one asked for and the one registered.
  it 'asks for the evidence type the card named, and registers it' do
    described_class.call(identity:, journey:, requirement_uuid:, country_code: 'AT',
      evidence_type_id: 'https://sr/AT/198ab7cc', evidence_request_client: client, token_writer:)

    expect(client).to have_received(:fetch).with(hash_including(evidence_type_id: 'https://sr/AT/198ab7cc'))
    expect(Demo::Request.sole.evidence_type_id).to eq('https://sr/AT/198ab7cc')
  end

  # Chapter 4.7 §2.5.1: « The initial ConversationId for a conversation MAY be
  # assigned by the Online Procedure Portal or its Intermediary Platform. » The
  # journey named it when the authentication opened it, so nothing is minted
  # here and two clicks made in the same instant go out under the one
  # conversation.
  it 'asks under the conversation the journey already carries' do
    result

    expect(client).to have_received(:fetch).with(hash_including(conversation_id: 'une-conversation'))
  end

  # Chapter 4.10 §4.1, informative, has a later delivery placed against « any
  # known current user and/or user session », so the exchange becomes one of them
  # the instant its identifier exists: a document arriving on a request absent
  # from the register is refused.
  it 'registers the request, so that the evidence can later be placed on it' do
    result

    expect(Demo::Request.sole)
      .to have_attributes(exchange_id: 'un-échange', conversation_id: 'une-conversation', evidence: nil)
  end

  # What a zone reads its own request back from: the journey that clicked and
  # the requirement its card is about.
  it 'files the journey that clicked and the requirement it clicked under' do
    result

    expect(Demo::Request.sole)
      .to have_attributes(journey_id: 'un-parcours', requirement_uuid: '00000000-0000-0000-0000-000000000000',
        country_code: 'FI')
  end

  it 'registers nothing when the contract refused' do
    allow(client).to receive(:fetch).and_return(Demo::ContractAnswer.new(status: 422, payload: {}))

    result

    expect(Demo::Request.count).to be_zero
  end

  describe 'the refusals told apart by status' do
    {
      422 => :demo_refused,
      501 => :demo_locked,
      502 => :demo_not_forwarded,
      500 => :demo_unexpected,
    }.each do |status, key|
      it "answers #{status} with #{key}" do
        allow(client).to receive(:fetch)
          .and_return(Demo::ContractAnswer.new(status:, payload: { 'erreur' => 'ce qui a été rendu' }))

        expect(result.error).to include(key:)
      end
    end
  end

  # `EB:ERR:0001` travels in the message and never in the status, so the message
  # has to reach the page whichever refusal it was.
  it 'carries the message the contract returned' do
    allow(client).to receive(:fetch)
      .and_return(Demo::ContractAnswer.new(status: 422, payload: { 'erreur' => 'EB:ERR:0001 : refus' }))

    expect(result.error[:errors]).to include('EB:ERR:0001 : refus')
  end

  # The one refusal whose wording cannot name what happened.
  it 'spells out the status of an answer it has no sentence for' do
    allow(client).to receive(:fetch).and_return(Demo::ContractAnswer.new(status: 500))

    expect(result.error[:errors]).to eq(['500'])
  end

  it 'reports a contract it could not reach at all as unreachable' do
    allow(client).to receive(:fetch).and_raise(Faraday::ConnectionFailed, 'connexion refusée')

    expect(result.error).to include(key: :demo_unreachable)
  end
end
