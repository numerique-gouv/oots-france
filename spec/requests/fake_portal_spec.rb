require 'rails_helper'

RSpec.describe 'The fake procedure portal' do
  it 'places the card from the loop address, pinned by its digest (OOTS-351 RG41)' do
    get fake_portal_path

    expect(response.body).to include('<oots-justificatif', Card::LoaderEndpoint.integrity('v1.0.6'),
      Card::LoaderEndpoint.integrity('v1.0.6', 'css'), '<noscript>')
  end

  it 'holds the loader back on demand, for the placeholder to be looked at' do
    get fake_portal_path(attente: 5)

    expect(response.body).to include('<template id="chargeur-retenu">', '5000')
    expect(response.body).not_to include(' defer')
  end

  it 'answers no token without its session cookie' do
    post fake_portal_token_path, params: '{}', headers: { 'Content-Type' => 'application/json' }

    expect(response).to have_http_status(:unauthorized)
  end

  it 'seals a call token naming the exchange asked for' do
    get fake_portal_path
    post fake_portal_token_path, params: { echange: 'aaaa-1' }.to_json, headers: { 'Content-Type' => 'application/json' }

    claims, = JWT.decode(response.parsed_body['jeton'], nil, false)
    expect(claims).to include('echange' => 'aaaa-1', 'iss' => FakePortalController::SIRET)
  end
end
