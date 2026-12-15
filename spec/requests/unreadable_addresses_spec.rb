require 'rails_helper'

# An address of the requester contract Rails refuses to read before any
# callback — a query string or a path decoding to bytes that are not UTF-8, or
# parameters it cannot build: the caller still reads unreadable_body, as for a
# null character in the same place.
RSpec.describe 'An address of /api/v1 Rails refuses to read' do
  with_and_without_token = [{}, { 'Authorization' => 'Bearer un-jeton' }].freeze

  let(:exchange_id) { 'f5b2a0e4-6c1d-4b8e-9a3f-2d7c8e1b0a94' }

  let(:reason) { I18n.t('controllers.renders_contract_refusals.unreadable_text') }

  before { allow(Settings).to receive(:evidence_request_enabled?).and_return(true) }

  shared_examples 'an unreadable request' do
    [{}, { 'Accept' => 'application/json' }].each do |headers|
      it "answers 400 under unreadable_body#{' when JSON is asked for' if headers.any?}" do
        send(verb, address, headers:)

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body).to eq('code' => 'unreadable_body', 'error' => reason)
      end
    end
  end

  # Nobody is authenticated yet: the refusal goes to the application log, on
  # one line of valid UTF-8, and the exchange log takes nothing of it.
  shared_examples 'a refusal written to the application log' do
    with_and_without_token.each do |headers|
      it "writes one line to the application log and nothing to the exchange log#{' under a token' if headers.any?}" do
        lines = turned_away_lines do
          expect { send(verb, address, headers:) }.not_to change(AuditEvent, :count)
        end

        expect(lines.sole).to include('unreadable_body', verb.to_s.upcase)
        expect(lines.sole).to be_valid_encoding
        expect(lines.sole).not_to include("\n", 'un-jeton')
      end
    end
  end

  describe 'in the query string' do
    {
      'POST /api/v1/evidence_requests' => [:post, '/api/v1/evidence_requests'],
      'GET /api/v1/evidence_requests/:exchange_id' => [:get, '/api/v1/evidence_requests/%<id>s'],
      'POST /api/v1/evidence_requests/:exchange_id/preview' => [:post, '/api/v1/evidence_requests/%<id>s/preview'],
      'GET /api/v1/evidence_requests/:exchange_id/document' => [:get, '/api/v1/evidence_requests/%<id>s/document'],
    }.each do |route, (route_verb, path)|
      describe "on #{route}" do
        let(:verb) { route_verb }
        let(:address) { "#{format(path, id: exchange_id)}?x=%FF" }

        it_behaves_like 'an unreadable request'
        it_behaves_like 'a refusal written to the application log'
      end
    end

    describe 'on GET /api/v1/resolution' do
      let(:verb) { :get }
      let(:address) { '/api/v1/resolution?procedureCode=%FF&countryCode=DE' }

      it_behaves_like 'an unreadable request'

      it 'journals nothing, as for a null character' do
        expect { get address }.not_to change(AuditEvent, :count)
      end
    end
  end

  describe 'in the path' do
    {
      'GET /api/v1/evidence_requests/:exchange_id' => [:get, '/api/v1/evidence_requests/%FF'],
      'POST /api/v1/evidence_requests/:exchange_id/preview' => [:post, '/api/v1/evidence_requests/%FF/preview'],
      'GET /api/v1/evidence_requests/:exchange_id, the query string unreadable too' => [:get, '/api/v1/evidence_requests/%FF?x=%FF'],
      'GET /api/v1/evidence_requests/:exchange_id/document' => [:get, '/api/v1/evidence_requests/%FF/document'],
    }.each do |route, (route_verb, path)|
      describe "on #{route}" do
        let(:verb) { route_verb }
        let(:address) { path }

        it_behaves_like 'an unreadable request'
        it_behaves_like 'a refusal written to the application log'
      end
    end

    it 'reads a path in valid UTF-8 as usual' do
      register_reader
      get '/api/v1/evidence_requests/%C3%A9', headers: bearer(call_token)

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('unknown_exchange')
    end
  end

  describe 'in parameters Rails refuses to build' do
    let(:reason) { I18n.t('controllers.renders_contract_refusals.unreadable_parameters') }

    {
      'POST /api/v1/evidence_requests' => [:post, '/api/v1/evidence_requests'],
      'GET /api/v1/evidence_requests/:exchange_id' => [:get, '/api/v1/evidence_requests/%<id>s'],
      'POST /api/v1/evidence_requests/:exchange_id/preview' => [:post, '/api/v1/evidence_requests/%<id>s/preview'],
      'GET /api/v1/evidence_requests/:exchange_id/document' => [:get, '/api/v1/evidence_requests/%<id>s/document'],
    }.each do |route, (route_verb, path)|
      describe "on #{route}" do
        let(:verb) { route_verb }
        let(:address) { "#{format(path, id: exchange_id)}?a=1&a[b]=2" }

        it_behaves_like 'an unreadable request'
        it_behaves_like 'a refusal written to the application log'
      end
    end

    describe 'on GET /api/v1/resolution' do
      let(:verb) { :get }
      let(:address) { '/api/v1/resolution?a=1&a[b]=2' }

      it_behaves_like 'an unreadable request'

      it 'journals nothing, as for a null character' do
        expect { get address }.not_to change(AuditEvent, :count)
      end
    end

    it 'refuses a query string nested deeper than Rails builds' do
      depth = ActionDispatch::ParamBuilder.default.param_depth_limit + 1
      post "/api/v1/evidence_requests?a#{'[a]' * depth}=1"

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body).to eq('code' => 'unreadable_body', 'error' => reason)
    end

    # Only the query string is read back for its bytes: a form body that is
    # not UTF-8 reaches the caller as parameters Rails could not build.
    { 'of a conflicting shape' => 'a=1&a[b]=2', 'carrying bytes that are not UTF-8' => 'x=%FF' }.each do |kind, body|
      it "refuses a form body #{kind}, outside the exchange log" do
        lines = turned_away_lines do
          expect { post '/api/v1/evidence_requests', params: body, headers: { 'Content-Type' => 'application/x-www-form-urlencoded' } }
            .not_to change(AuditEvent, :count)
        end

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body).to eq('code' => 'unreadable_body', 'error' => reason)
        expect(lines.sole).to include('unreadable_body')
      end
    end
  end

  # CA5 and CA6 of OOTS-388: a body that does not parse, on both routes that
  # take one, is refused before any token is read.
  describe 'in a body that is no JSON' do
    {
      'POST /api/v1/evidence_requests' => '/api/v1/evidence_requests',
      'POST /api/v1/evidence_requests/:exchange_id/preview' => '/api/v1/evidence_requests/%<id>s/preview',
    }.each do |route, path|
      with_and_without_token.each do |token|
        it "writes the refusal on #{route} to the application log alone#{' under a token' if token.any?}" do
          lines = turned_away_lines do
            expect { post format(path, id: exchange_id), params: '{pas du json', headers: token.merge('Content-Type' => 'application/json') }
              .not_to change(AuditEvent, :count)
          end

          expect(response).to have_http_status(:bad_request)
          expect(lines.sole).to include('unreadable_body')
          expect(lines.sole).not_to include('un-jeton', 'pas du json')
        end
      end
    end
  end

  # The refusal comes first, as for a null character: neither the closed
  # service nor the missing token is the caller's to read before it.
  describe 'with the querying closed and no token' do
    before { allow(Settings).to receive(:evidence_request_enabled?).and_return(false) }

    {
      '/api/v1/evidence_requests?x=%FF' => :post,
      '/api/v1/evidence_requests?a=1&a[b]=2' => :post,
      '/api/v1/evidence_requests/%FF' => :get,
    }.each do |address, verb|
      it "refuses #{address} as unreadable" do
        send(verb, address)

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body['code']).to eq('unreadable_body')
      end
    end
  end

  # The prefix the middleware guards is the one the routes of the contract
  # are served under: a contract route outside it would answer Rails' page.
  it 'guards every route of the requester contract' do
    contract_paths = Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller]
      route.path.spec.to_s if controller && "#{controller}_controller".camelize.constantize < RendersContractRefusals
    end

    expect(contract_paths).to all(start_with(UnreadableContractPath::PREFIX))
  end

  describe 'outside the requester contract' do
    it 'leaves an address nothing serves under /api/v1 a 404' do
      get '/api/v1/inconnu?x=%FF'

      expect(response).to have_http_status(:not_found)
    end

    it 'leaves to Rails parameters it refuses on a route of the rest of the application' do
      get '/retour/x?a=1&a[b]=2'

      expect(response).to have_http_status(:bad_request)
      expect(response.media_type).not_to eq('application/json')
    end

    it 'leaves a route of the rest of the application to Rails' do
      get '/retour/%FF'

      expect(response).to have_http_status(:bad_request)
      expect(response.media_type).not_to eq('application/json')
    end
  end
end
