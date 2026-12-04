require 'rails_helper'

# An address of the requester contract Rails refuses to read before any
# callback — a query string or a path decoding to bytes that are not UTF-8, or
# parameters it cannot build: the caller still reads corps_illisible, as for a
# null character in the same place.
RSpec.describe 'An address of /api/v1 Rails refuses to read' do
  let(:exchange_id) { 'f5b2a0e4-6c1d-4b8e-9a3f-2d7c8e1b0a94' }

  let(:reason) { I18n.t('controllers.renders_contract_refusals.unreadable_text') }

  before { allow(Settings).to receive(:evidence_request_enabled?).and_return(true) }

  shared_examples 'an unreadable request' do
    [{}, { 'Accept' => 'application/json' }].each do |headers|
      it "answers 400 under corps_illisible#{' when JSON is asked for' if headers.any?}" do
        send(verb, address, headers:)

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body).to eq('code' => 'corps_illisible', 'erreur' => reason)
      end
    end
  end

  shared_examples 'a journalled refusal' do
    it 'journals the refusal, in valid UTF-8' do
      expect { send(verb, address) }.to change(AuditEvent, :count).by(1)

      expect(AuditEvent.last).to have_attributes(event_type: 'request_refused')
      expect(AuditEvent.last.detail).to be_valid_encoding
    end
  end

  describe 'in the query string' do
    {
      'POST /api/v1/demandes' => [:post, '/api/v1/demandes'],
      'GET /api/v1/demandes/:exchange_id' => [:get, '/api/v1/demandes/%<id>s'],
      'POST /api/v1/demandes/:exchange_id/previsualisation' => [:post, '/api/v1/demandes/%<id>s/previsualisation'],
    }.each do |route, (route_verb, path)|
      describe "on #{route}" do
        let(:verb) { route_verb }
        let(:address) { "#{format(path, id: exchange_id)}?x=%FF" }

        it_behaves_like 'an unreadable request'
        it_behaves_like 'a journalled refusal'
      end
    end

    describe 'on GET /api/v1/resolution' do
      let(:verb) { :get }
      let(:address) { '/api/v1/resolution?codeDemarche=%FF&codePays=DE' }

      it_behaves_like 'an unreadable request'

      it 'journals nothing, as for a null character' do
        expect { get address }.not_to change(AuditEvent, :count)
      end
    end
  end

  describe 'in the path' do
    {
      'GET /api/v1/demandes/:exchange_id' => [:get, '/api/v1/demandes/%FF'],
      'POST /api/v1/demandes/:exchange_id/previsualisation' => [:post, '/api/v1/demandes/%FF/previsualisation'],
      'GET /api/v1/demandes/:exchange_id, the query string unreadable too' => [:get, '/api/v1/demandes/%FF?x=%FF'],
    }.each do |route, (route_verb, path)|
      describe "on #{route}" do
        let(:verb) { route_verb }
        let(:address) { path }

        it_behaves_like 'an unreadable request'
        it_behaves_like 'a journalled refusal'
      end
    end

    it 'reads a path in valid UTF-8 as usual' do
      register_reader
      get '/api/v1/demandes/%C3%A9', headers: bearer(call_token)

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('demande_inconnue')
    end
  end

  describe 'in parameters Rails refuses to build' do
    let(:reason) { I18n.t('controllers.renders_contract_refusals.unreadable_parameters') }

    {
      'POST /api/v1/demandes' => [:post, '/api/v1/demandes'],
      'GET /api/v1/demandes/:exchange_id' => [:get, '/api/v1/demandes/%<id>s'],
      'POST /api/v1/demandes/:exchange_id/previsualisation' => [:post, '/api/v1/demandes/%<id>s/previsualisation'],
    }.each do |route, (route_verb, path)|
      describe "on #{route}" do
        let(:verb) { route_verb }
        let(:address) { "#{format(path, id: exchange_id)}?a=1&a[b]=2" }

        it_behaves_like 'an unreadable request'
        it_behaves_like 'a journalled refusal'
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
      post "/api/v1/demandes?a#{'[a]' * depth}=1"

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body).to eq('code' => 'corps_illisible', 'erreur' => reason)
    end

    # Only the query string is read back for its bytes: a form body that is
    # not UTF-8 reaches the caller as parameters Rails could not build.
    { 'of a conflicting shape' => 'a=1&a[b]=2', 'carrying bytes that are not UTF-8' => 'x=%FF' }.each do |kind, body|
      it "refuses a form body #{kind}" do
        post '/api/v1/demandes', params: body, headers: { 'Content-Type' => 'application/x-www-form-urlencoded' }

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body).to eq('code' => 'corps_illisible', 'erreur' => reason)
      end
    end
  end

  # The refusal comes first, as for a null character: neither the closed
  # service nor the missing token is the caller's to read before it.
  describe 'with the querying closed and no token' do
    before { allow(Settings).to receive(:evidence_request_enabled?).and_return(false) }

    {
      '/api/v1/demandes?x=%FF' => :post,
      '/api/v1/demandes?a=1&a[b]=2' => :post,
      '/api/v1/demandes/%FF' => :get,
    }.each do |address, verb|
      it "refuses #{address} as unreadable" do
        send(verb, address)

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body['code']).to eq('corps_illisible')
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
