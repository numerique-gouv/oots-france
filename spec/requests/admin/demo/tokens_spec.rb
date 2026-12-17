require 'rails_helper'

# The token route the request card of each requirement names on the documents
# page, as the server of a service provider's portal exposes it (OOTS-395 RG4
# to RG6, RG21).
RSpec.describe 'Admin::Demo::Tokens' do
  let(:requirement) { '00000000-0000-0000-0000-000000000000' }
  let(:exchange) { 'aaaaaaaa-0000-4000-8000-000000000042' }

  before do
    sign_in
    identify_demo_user
    stub_oots_france_public_keys
  end

  def ask(body = {}, uuid: requirement, version: 'v2.0', procedure: 'T1')
    post admin_demo_card_token_path(requirement: uuid, version:, procedure:), params: body.to_json,
      headers: { 'Content-Type' => 'application/json' }
  end

  def journey_id = Demo::Journey.from_session(session[:demo_journey]).id

  def reference = Demo::Request.reference(journey_id:, requirement_uuid: requirement)

  def token = response.parsed_body['token']

  def beneficiary_claims = JWT.decode(JWE.decrypt(token, oots_france_key), nil, false).first

  def call_claims = JWT.decode(token, nil, false).first

  # CA4: the identity FranceConnect+ attested, under the SIRET of the entrance,
  # naming the journey and the card.
  it 'seals a beneficiary token on the identity of the journey, naming the card' do
    ask

    expect(response).to have_http_status(:ok)
    expect(beneficiary_claims).to include('iss' => Demo::Entrance::CONSOLE.requester_id, 'reference' => reference)
  end

  # CA1 of OOTS-438: identified by the fake FranceConnect+, the user is sent
  # back to it by the preview space.
  it 'says in the beneficiary token that the fake FranceConnect+ attested the identity' do
    ask

    expect(beneficiary_claims).to include('fakeFranceConnect' => true)
  end

  # CA5: an exchange the card opened is learnt from its state, the first time
  # the card asks for it, and read under the server's own call token.
  it 'seals a call token for an exchange whose state names the card, and keeps it' do
    stub_exchange_state(exchange, reference:)

    ask({ exchange: exchange })

    expect(response).to have_http_status(:ok)
    expect(call_claims).to include('iss' => Demo::Entrance::CONSOLE.requester_id, 'exchange' => exchange)
    expect(Demo::Request.exchanges(journey_id:, requirement_uuid: requirement)).to eq([exchange])
    expect(state_read_under(Demo::Entrance::CONSOLE.requester_id, exchange)).to have_been_made.once
  end

  it 'reads the state no more once the exchange is kept' do
    stub_exchange_state(exchange, reference:)
    ask({ exchange: exchange })

    ask({ exchange: exchange })

    expect(response).to have_http_status(:ok)
    expect(a_request(:get, %r{/api/v1/evidence_requests/#{exchange}})).to have_been_made.once
  end

  # CA6: chapter 1 §4.2 makes the evidence available « to the specific
  # procedure end-user that issued the query ».
  it 'refuses an exchange another card or another journey opened, keeping nothing' do
    stub_exchange_state(exchange, reference: Demo::Request.reference(journey_id: 'un-autre', requirement_uuid: requirement))
    allow(Rails.logger).to receive(:warn).and_call_original

    ask({ exchange: exchange })

    expect(response).to have_http_status(:forbidden)
    expect(Demo::Request.count).to eq(0)
    expect(Rails.logger).to have_received(:warn).with(/#{exchange}/)
  end

  it 'refuses an exchange the contract will not read' do
    stub_exchange_state(exchange, http_status: 404)

    ask({ exchange: exchange })

    expect(response).to have_http_status(:forbidden)
  end

  it 'answers 503 when the contract cannot be reached, and logs why' do
    stub_request(:get, %r{/api/v1/evidence_requests/#{exchange}}).to_timeout
    allow(Rails.logger).to receive(:warn).and_call_original

    ask({ exchange: exchange })

    expect(response).to have_http_status(:service_unavailable)
    expect(Rails.logger).to have_received(:warn).with(/Jeton/i)
  end

  # Read from the raw body, whatever type it claims.
  it 'refuses a body that is no JSON' do
    post admin_demo_card_token_path(requirement:, version: 'v2.0', procedure: 'T1'), params: '{',
      headers: { 'Content-Type' => 'text/plain' }

    expect(response).to have_http_status(:bad_request)
  end

  it 'refuses a requirement that is no UUID' do
    ask(uuid: 'pas-un-uuid')

    expect(response).to have_http_status(:not_found)
  end

  it 'refuses a browser that walks another line or procedure, or none' do
    ask(version: 'v1.2')
    expect(response).to have_http_status(:unauthorized)

    ask(procedure: '00')
    expect(response).to have_http_status(:unauthorized)

    allow(Demo::Journey).to receive(:from_session).and_return(nil)
    ask
    expect(response).to have_http_status(:unauthorized)
  end

  # The loader sends no CSRF token: the browser's `Origin` stands for it.
  describe 'under forgery protection' do
    # Turned on for the call alone: signing in and identifying post forms
    # this spec has no token for.
    def post_from(origin, site = nil)
      ActionController::Base.allow_forgery_protection = true
      post admin_demo_card_token_path(requirement:, version: 'v2.0', procedure: 'T1'), params: '{}',
        headers: { 'Content-Type' => 'application/json', 'Origin' => origin, 'Sec-Fetch-Site' => site }.compact
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it 'answers a call from the page itself, by its origin or by the fetch metadata alone' do
      post_from('http://www.example.com')
      expect(response).to have_http_status(:ok)

      post_from(nil, 'same-origin')
      expect(response).to have_http_status(:ok)
    end

    it 'refuses a call from another origin, or saying neither' do
      post_from('https://ailleurs.example', 'same-origin')
      expect(response).to have_http_status(:unprocessable_content)

      post_from(nil, 'cross-site')
      expect(response).to have_http_status(:unprocessable_content)

      post_from(nil)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  # CA21: the public entrance asks under its own SIRET.
  it 'seals under the SIRET of the public entrance on the public demonstration' do
    declare_france_connect(fake_france_connect)
    identify_demo_user(entrance: Demo::Entrance::PUBLIC)

    post demonstration_card_token_path(requirement:, version: 'v2.0', procedure: 'T1'), params: '{}',
      headers: { 'Content-Type' => 'application/json' }

    expect(response).to have_http_status(:ok)
    expect(beneficiary_claims['iss']).to eq(Demo::Entrance::PUBLIC.requester_id)
  end
end
