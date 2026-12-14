require 'rails_helper'

RSpec.describe Demo::CallTokenWriter do
  subject(:token) { described_class.new.call(exchange_id, requester_id: '00000000000003') }

  let(:exchange_id) { 'aaaaaaaa-0000-4000-8000-000000000001' }

  # The two halves belong in one example: it is that OOTS-France opens *this*
  # token with the keys the demonstration publishes that the reading rests on.
  describe 'the token OOTS-France then opens' do
    subject(:opened) { CallToken.new(requesters:).open(token) }

    let(:requesters) { Directories::EvidenceRequesters.new }

    before do
      RequesterRegistration.register!(siret: '00000000000003', name: 'Université',
        jwks_url: 'http://oots.test/demo/auth/cles_publiques', procedures: { '00' => nil })
      stub_request(:get, 'http://oots.test/demo/auth/cles_publiques')
        .to_return(body: PublicKeySet.new(Settings.demo_signing_key_jwk, use: 'sig').to_h.to_json,
          headers: { 'Content-Type' => 'application/json' })
    end

    it 'is accepted, under the entrance, and narrowed to the exchange read' do
      expect(opened.requester.id).to eq('00000000000003')
      expect(opened.exchange_id).to eq(exchange_id)
    end
  end

  it 'expires within the five minutes the contract admits' do
    claims, = JWT.decode(token, nil, false)

    expect(claims['exp']).to be_within(5).of(5.minutes.from_now.to_i)
  end
end
