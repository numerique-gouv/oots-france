require 'rails_helper'

RSpec.describe 'The click on the request card' do
  let(:exchange_id) { DemoContractStubs::ACCEPTED_EXCHANGE }
  let(:named) { card_named }
  let(:uuid) { EvidenceType.new(id: CardContractStubs::DIPLOMA).uuid }

  before { register_portal }

  def click(**params)
    post card_request_path, params: card_parameters(type: uuid, lignes: named.to_json, **params)
  end

  it 'sends the requirement, the type and the answers the user saw (RG16)' do
    stub_evidence_request

    click(jeton: 'jeton-du-portail', reponses: { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } })

    expect(evidence_request_query).to include('idExigence' => CardContractStubs::CARD_REQUIREMENT,
      'idTypeJustificatif' => CardContractStubs::DIPLOMA, 'classificationFournisseur' => { 'q-1' => 'Sorbonne' })
    expect(contract_demands.last.headers['Authorization']).to eq('Bearer jeton-du-portail')
  end

  it 'keeps what it asked, and neither the identity nor the evidence (RG43)' do
    stub_evidence_request

    click(jeton: 'jeton-du-portail', reponses: { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } })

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

    click(jeton: 'jeton-du-portail')

    expect(response.headers['Deferred-Fragment']).to eq('1')
    expect(response.body).to include(%(data-exchange="#{exchange_id}"), 'data-state="pending"')
  end

  it 'asks nothing of the contract without a token from the portal, and says OOTS unavailable (RG8)' do
    stub_evidence_request

    click

    expect(contract_demands).to be_empty
    expect(response.parsed_body.text).to include("OOTS n'est pas disponible")
    expect(response.body).to include('data-issue="indisponible"')
  end

  it 'keeps nothing of a request the contract refused, and says OOTS unavailable (RG23, RG44)' do
    stub_evidence_request(status: 502, body: { code: 'passerelle_refusee', erreur: 'Refusée' }.to_json)

    click(jeton: 'jeton-du-portail')

    expect(Card::Request.count).to eq(0)
    expect(response.parsed_body.text).to include("OOTS n'est pas disponible")
    expect(response.body).to include('data-issue="indisponible"')
  end

  it 'refuses a type the card did not show' do
    click(jeton: 'jeton-du-portail', type: '00000000-0000-0000-0000-000000000000')

    expect(response).to have_http_status(:unprocessable_content)
  end
end
