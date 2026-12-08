require 'rails_helper'

# The checks the console shares are proven by the console's own spec; this one
# proves what the space adds.
RSpec.describe ProviderSpace::CompleteProConnectSignIn do
  let!(:instance) { stub_pro_connect(email: 'c.durand@bourses-exemple.gouv.fr') }
  let(:expected) { { 'state' => 's' * 32, 'nonce' => 'le-nonce-de-depart' } }

  def complete = described_class.call(instance:, expected:, code: 'un-code', state: 's' * 32)

  def userinfo(**claims)
    stub_pro_connect_userinfo({ 'sub' => ProConnectStubs::AGENT_SUB, 'email' => 'c.durand@bourses-exemple.gouv.fr',
                                **claims.stringify_keys })
  end

  before { stub_pro_connect_tokens(signed_by_pro_connect(pro_connect_id_token_claims)) }

  it 'answers the agent, their address and their SIRET, whatever the domain of the address' do
    userinfo(siret: '00000000000017')

    result = complete

    expect(result.provider_agent).to eq(ProviderAgent.new(email: 'c.durand@bourses-exemple.gouv.fr',
      siret: '00000000000017'))
    expect(result.id_token.split('.').size).to eq(3)
  end

  it 'presents the code on the return address of the space' do
    userinfo(siret: '00000000000017')

    complete

    expect(a_request(:post, ProConnectStubs::TOKEN_ENDPOINT).with(body: hash_including(
      'redirect_uri' => "#{ProConnectStubs::CONSOLE_URL}/espace-fournisseur/proconnect/retour_connexion",
    ))).to have_been_made
  end

  {
    'no SIRET' => {},
    'a SIRET of thirteen digits' => { siret: '0000000000017' },
    'a SIRET with spaces' => { siret: '000 000 000 00017' },
    'a SIRET that is no string' => { siret: 17 },
  }.each do |what, claims|
    it "refuses a UserInfo with #{what}" do
      userinfo(**claims)

      expect(complete.error).to include(key: :sign_in_failed, errors: [/SIRET/])
    end
  end

  it 'refuses a return when ProConnect cannot be reached' do
    stub_request(:post, ProConnectStubs::TOKEN_ENDPOINT).to_timeout

    expect(complete.error[:key]).to eq(:sign_in_failed)
  end
end
