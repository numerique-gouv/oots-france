require 'rails_helper'

# What bounds one request of the card, and how many a browser may make: the
# time spent reading states (OOTS-426 RG16, RG17), and the counts of its
# routes that reach the contract (RG19 to RG22).
RSpec.describe 'The limits of the request card' do
  include ActiveSupport::Testing::TimeHelpers

  before do
    stub_code_list
    register_portal
  end

  describe 'the time spent reading states' do
    let(:exchange_ids) { Array.new(10) { |index| format('aaaaaaaa-0000-4000-8000-%012d', index + 1) } }
    let(:tokens) { exchange_ids.index_with { |id| card_call_token(id) } }

    # Each reading takes two seconds, as one waiting on its requester's keys would.
    before do
      exchange_ids.each do |id|
        stub_request(:get, "#{Settings.oots_france_url}/api/v1/evidence_requests/#{id}").to_return do
          travel 2.seconds
          { status: 200, body: { exchange: id, status: 'sent' }.to_json, headers: { 'Content-Type' => 'application/json' } }
        end
      end
    end

    def readings_started
      WebMock::RequestRegistry.instance.requested_signatures.hash.keys
        .count { |signature| signature.method == :get && signature.uri.path.include?('/evidence_requests/') }
    end

    # CA15: begun at 0, 2, … 14 seconds, the ninth would begin past fifteen.
    it 'starts no reading past fifteen seconds, and says the others unanswered' do
      post card_state_path, params: card_parameters(tokens:)

      expect(readings_started).to eq(8)
      blocks = response.parsed_body.css('[data-card-request-block]')
      expect(blocks.size).to eq(10)
      expect(blocks.pluck('data-state')).to eq((['pending'] * 8) + (['failed'] * 2))
    end

    # CA16: the second pass of a confirmation reads under the same budget,
    # where a budget of its own would start eight readings more. Nine in the
    # first pass, the exchange awaiting its confirmation being read at once.
    it 'counts the second pass of a confirmation in the same fifteen seconds' do
      first = exchange_ids.first
      stub_exchange_state(first, status: 'preview_required')
      card_request(first)
      stub_preview_confirmation(first)

      post card_preview_confirmation_path, params: card_parameters(exchange: exchange_ids.first, token: 'jeton', tokens:)

      expect(readings_started).to eq(9)
    end
  end

  describe 'the rate' do
    let(:exchange_id) { DemoContractStubs::ACCEPTED_EXCHANGE }
    let(:tokens) { { exchange_id => card_call_token(exchange_id) } }

    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      stub_const('CountsCalls::LIMIT', 2)
      stub_const('Card::StatesController::STATE_LIMIT', 3)
      stub_resolution
      stub_exchange_state(exchange_id, status: 'sent')
    end

    def change_country(**headers) = patch(card_country_path, params: card_parameters(country: 'DE'), headers:)

    def read_states(**headers) = post(card_state_path, params: card_parameters(tokens:), headers:)

    def contract_calls
      WebMock::RequestRegistry.instance.requested_signatures.hash.keys
        .count { |signature| signature.uri.to_s.start_with?(Settings.oots_france_url) }
    end

    # CA17, and every other gesture of the card sharing the count.
    { 'the request' => -> { post card_request_path, params: card_parameters(tokens:) },
      'the confirmation of a preview' => lambda {
        post card_preview_confirmation_path, params: card_parameters(exchange: exchange_id, token: 'jeton', tokens:)
      },
      'the page' => -> { get card_path(card_parameters) },
      'the resumption' => -> { post card_resume_path, params: card_parameters(tokens:) },
      'the choice of a combination' => -> { patch card_evidence_type_list_path, params: card_parameters },
      'the answers to the questions' => -> { patch card_provider_classification_path, params: card_parameters } }
      .each do |route, call|
      it "refuses #{route} past the count the other gestures share, without calling the contract" do
        2.times { change_country }
        called = contract_calls

        instance_exec(&call)

        expect(response).to have_http_status(:too_many_requests)
        expect(response.headers['Retry-After']).to eq('60')
        expect(contract_calls).to eq(called)
      end
    end

    it 'tells the loader the page was refused for the count (OOTS-499 RG1)' do
      2.times { change_country }

      get card_path(card_parameters)

      expect(response.body).to include('data-card-issue="unavailable"', 'data-card-reason="rate_limited"')
    end

    # CA18.
    it 'refuses the readings of states past their own count, and serves another address' do
      3.times { read_states }
      called = contract_calls

      read_states
      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers['Retry-After']).to eq('60')
      expect(contract_calls).to eq(called)

      read_states('X-Forwarded-For' => '203.0.113.7')
      expect(response).to have_http_status(:ok)
    end

    # CA19.
    it 'reads states once the count of the other gestures is spent' do
      3.times { change_country }

      read_states

      expect(response).to have_http_status(:ok)
    end

    it 'changes country once the count of the readings is spent' do
      4.times { read_states }

      change_country

      expect(response).to have_http_status(:ok)
    end
  end
end
