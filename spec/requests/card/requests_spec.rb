require 'rails_helper'

RSpec.describe 'The click on the request card' do
  let(:exchange_id) { DemoContractStubs::ACCEPTED_EXCHANGE }
  let(:named) { card_named }
  let(:uuid) { EvidenceType.new(id: CardContractStubs::DIPLOMA).uuid }

  before { register_portal }

  def click(**params)
    post card_request_path, params: card_parameters(type: uuid, lines: named.to_json, **params)
  end

  it 'sends the requirement, the type and the answers the user saw (OOTS-351 RG16)' do
    stub_evidence_request

    click(token: 'jeton-du-portail', answers: { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } })

    expect(evidence_request_query).to include('requirementId' => CardContractStubs::CARD_REQUIREMENT,
      'evidenceTypeId' => CardContractStubs::DIPLOMA, 'providerClassification' => { 'q-1' => 'Sorbonne' })
    expect(contract_demands.last.headers['Authorization']).to eq('Bearer jeton-du-portail')
  end

  it 'asks in the line and outside the procedure the demonstration card names (OOTS-395 RG12, RG13)' do
    stub_evidence_request

    click(token: 'jeton-du-portail', specification: 'oots-edm:v1.2', requirementOutsideProcedure: '1')

    expect(evidence_request_query).to include('specification' => 'oots-edm:v1.2', 'requirementOutsideProcedure' => true)
  end

  it 'keeps what it asked, and neither the identity nor the evidence (OOTS-351 RG43)' do
    stub_evidence_request

    click(token: 'jeton-du-portail', answers: { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } })

    kept = Card::Request.find_by!(exchange_id:)
    expect(kept).to have_attributes(country_code: 'FR', requirement_id: CardContractStubs::CARD_REQUIREMENT,
      evidence_type_id: CardContractStubs::DIPLOMA, provider_name: 'Ministère de l’Éducation',
      provider_classifications: { 'q-1' => 'Sorbonne' })
    expect(Card::Request.column_names.grep(/name|identity|evidence\z/)).to contain_exactly(
      'requirement_name', 'evidence_type_name', 'provider_name',
    )
  end

  it 'answers the zone following the exchange opened' do
    stub_evidence_request

    click(token: 'jeton-du-portail')

    expect(response.headers['Deferred-Fragment']).to eq('1')
    expect(response.body).to include(%(data-exchange="#{exchange_id}"), 'data-state="pending"')
  end

  it 'asks nothing of the contract without a token from the portal, and says OOTS unavailable (OOTS-351 RG8)' do
    stub_evidence_request

    click

    expect(contract_demands).to be_empty
    expect(response.parsed_body.text).to include("OOTS n'est pas disponible")
    expect(response.body).to include('data-issue="unavailable"', 'data-reason="token_route_failed"')
  end

  it 'keeps nothing of a request the contract refused, and says OOTS unavailable (OOTS-351 RG23, RG44)' do
    stub_evidence_request(status: 502, body: { code: 'gateway_refused', error: 'Refusée' }.to_json)

    click(token: 'jeton-du-portail')

    expect(Card::Request.count).to eq(0)
    expect(response.parsed_body.text).to include("OOTS n'est pas disponible")
    expect(response.body).to include('data-issue="unavailable"', 'data-reason="request_refused"')
  end

  [422, 501].each do |status|
    it "keeps nothing of a request the contract answers #{status}, and says OOTS unavailable" do
      stub_evidence_request(status:, body: { code: 'refus', error: 'Refusée' }.to_json)

      click(token: 'jeton-du-portail')

      expect(Card::Request.count).to eq(0)
      expect(response.body).to include('data-issue="unavailable"')
    end
  end

  it 'refuses a type the card did not show' do
    click(token: 'jeton-du-portail', type: '00000000-0000-0000-0000-000000000000')

    expect(response).to have_http_status(:unprocessable_content)
  end

  it 'keeps of what the button carries only the shape the card writes' do
    stub_evidence_request
    named['types'] << 5
    named['label'] = "Dipl\u0000\u00f4me"

    click(token: 'jeton-du-portail')

    expect(response).to have_http_status(:ok)
    expect(Card::Request.find_by!(exchange_id:).combination).to include('types' => [include('id' => CardContractStubs::DIPLOMA)])
    expect(Card::Request.find_by!(exchange_id:).requirement_name).to be_nil
  end

  it 'says OOTS unavailable where the contract cannot be reached, keeping nothing' do
    stub_request(:post, %r{/api/v1/evidence_requests}).to_timeout

    click(token: 'jeton-du-portail')

    expect(response.headers['Deferred-Fragment']).to eq('1')
    expect(response.body).to include('data-issue="unavailable"')
    expect(Card::Request.count).to eq(0)
  end

  it 'asks nothing again for a type whose exchange is under way, saying where it stands' do
    stub_evidence_request
    card_request
    stub_exchange_state(exchange_id, status: 'sent')

    click(token: 'jeton-du-portail', tokens: { exchange_id => card_call_token(exchange_id) })

    expect(contract_demands).to be_empty
    expect(response.body).to include(%(data-exchange="#{exchange_id}"), 'data-state="pending"')
  end

  it 'asks nothing among exchanges it cannot place, and offers no button on them' do
    stub_evidence_request
    stub_exchange_state(exchange_id, status: 'failed', edmErrorCode: 'EDM:ERR:0008')

    click(token: 'jeton-du-portail', tokens: { exchange_id => card_call_token(exchange_id) })

    expect(contract_demands).to be_empty
    expect(response.parsed_body.css(%(form[action="#{card_request_path}"]))).to be_empty
  end

  it 'asks again for a type whose exchange ended without a document' do
    stub_evidence_request
    card_request
    stub_exchange_state(exchange_id, status: 'declined')

    click(token: 'jeton-du-portail', tokens: { exchange_id => card_call_token(exchange_id) })

    expect(contract_demands.size).to eq(1)
  end
end
