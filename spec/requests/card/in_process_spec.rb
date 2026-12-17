require 'rails_helper'

# The request card and the demonstration's token route reach the contract
# inside the process, with no double in between: no stub answers for the
# contract's addresses, and WebMock refuses any request that would leave for
# them, the key sets aside (OOTS-426 RG1, RG14, CA1, CA14).
RSpec.describe 'The contract called inside the process' do
  let(:portal_key) { OpenSSL::PKey::EC.generate('prime256v1') }

  before do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(true)
    stub_code_list
  end

  def publish_keys(url, *keys)
    stub_request(:get, url).to_return(body: { keys: keys.map { |key| JWT::JWK.new(key).export } }.to_json,
      headers: { 'Content-Type' => 'application/json' })
  end

  describe 'the request card' do
    let(:portal) { register_portal }
    let(:exchange) { create(:exchange, evidence_requester_id: portal.siret) }

    before do
      publish_keys(portal.jwks_url, portal_key)
      allow(Settings).to receive(:private_key_jwk)
        .and_return(JWT::JWK.new(our_decryption_key).export(include_private: true).transform_keys(&:to_s))
    end

    def sealed_call_token(exchange_id) = call_token(signing_key: portal_key, iss: portal.siret, exchange: exchange_id)

    it 'reads a state under the call token the portal sealed' do
      card_request(exchange.exchange_id)

      post card_state_path, params: card_parameters(tokens: { exchange.exchange_id => sealed_call_token(exchange.exchange_id) })

      expect(response.parsed_body.at_css('[data-card-request-block]')['data-state']).to eq('pending')
    end

    it 'opens an exchange under the beneficiary token the portal sealed, for the requester it names (CA2)' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_return(Interactor::Context.build(exchange:))

      post card_request_path, params: card_parameters(
        country: 'FR', lines: card_named.to_json, type: EvidenceType.new(id: CardContractStubs::DIPLOMA).uuid,
        token: requester_token(signing_key: portal_key, iss: portal.siret),
      )

      expect(EvidenceRequest::Fetch).to have_received(:call)
        .with(hash_including(requester: have_attributes(id: portal.siret), procedure_code: 'T1', country_code: 'FR'))
      expect(Card::Request.find_by(exchange_id: exchange.exchange_id)).to be_present
    end
  end

  # CA14: the five cards of one journey asking their call tokens.
  describe 'the token route of the demonstration' do
    let(:requirements) { Array.new(5) { |index| format('00000000-0000-4000-8000-%012d', index + 1) } }

    before do
      Demo::Registrations.register!(**PublicAddress.demo_registration(Demo::Registrations.address))
      stub_request(:get, PublicAddress.demo_key_set(Demo::Registrations.address))
        .to_return(body: PublicKeySet.new(Settings.demo_signing_key_jwk, use: PublicKeySet::SIGNATURE).to_h.to_json)
      sign_in
      identify_demo_user
    end

    def journey_id = Demo::Journey.from_session(session[:demo_journey]).id

    def ask(requirement, exchange_id)
      post admin_demo_card_token_path(requirement:, version: 'v2.0', procedure: 'T1'),
        params: { exchange: exchange_id }.to_json, headers: { 'Content-Type' => 'application/json' }
      response.status
    end

    def opened_by(requirement, journey: journey_id)
      create(:exchange, evidence_requester_id: Demo::Entrance::CONSOLE.requester_id,
        reference: Demo::Request.reference(journey_id: journey, requirement_uuid: requirement))
    end

    it 'seals each card its call token' do
      exchanges = requirements.map { |requirement| opened_by(requirement) }

      statuses = requirements.zip(exchanges).map { |requirement, exchange| ask(requirement, exchange.exchange_id) }

      expect(statuses).to all(eq(200))
    end

    it 'refuses an exchange another journey opened' do
      foreign = opened_by(requirements.first, journey: SecureRandom.uuid)

      expect(ask(requirements.first, foreign.exchange_id)).to eq(403)
    end
  end
end
