require 'rails_helper'

# OOTS-436: each address keeps its value, to the character (RG4).
RSpec.describe PublicAddress do
  before { allow(Settings).to receive(:oots_france_url).and_return('https://oots.example') }

  it 'composes the return address of an exchange and the address of the preview space' do
    expect(described_class.preview_return('abc')).to eq('https://oots.example/retour/abc')
    expect(described_class.preview_session('t', EdmSpecification::V2_0)).to eq('https://oots.example/previsualisation/v2.0/t')
  end

  it 'composes the return addresses declared to FranceConnect+ and ProConnect' do
    expect([described_class.demo_france_connect_sign_in, described_class.demo_france_connect_sign_out,
            described_class.preview_france_connect_sign_in,
            described_class.pro_connect_sign_in(ProConnectEntrance::CONSOLE),
            described_class.pro_connect_sign_out(ProConnectEntrance::CONSOLE),
            described_class.pro_connect_sign_in(ProConnectEntrance::PROVIDER_SPACE),
            described_class.pro_connect_sign_out(ProConnectEntrance::PROVIDER_SPACE)]).to eq(%w[
              https://oots.example/demo/franceconnect/retour_connexion
              https://oots.example/demo/franceconnect/retour_deconnexion
              https://oots.example/previsualisation_franceconnect/retour_connexion
              https://oots.example/admin/proconnect/retour_connexion
              https://oots.example/admin/proconnect/retour_deconnexion
              https://oots.example/espace-fournisseur/proconnect/retour_connexion
              https://oots.example/espace-fournisseur/proconnect/retour_deconnexion
            ])
  end

  it 'composes the key set of the deployment' do
    expect(described_class.key_set).to eq('https://oots.example/auth/public_keys')
  end

  it 'composes the addresses of a registration of the demonstration procedure under the base it is given' do
    expect(described_class.demo_registration('http://web:3000')).to eq(
      jwks_url: 'http://web:3000/demo/auth/public_keys', delivery_url: 'http://web:3000/demo/oots/document',
    )
    expect(described_class.demo_key_set('https://oots.example')).to eq('https://oots.example/demo/auth/public_keys')
  end
end
