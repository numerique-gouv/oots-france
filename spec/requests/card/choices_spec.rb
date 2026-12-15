require 'rails_helper'

RSpec.describe 'The choices made on the request card' do
  let(:question) { { id: 'q-1', libelles: { 'EN' => 'Which university?' }, type: 'string' } }

  before do
    stub_code_list
    register_portal
  end

  describe 'PATCH /carte/v1/pays' do
    it 'resolves the requirement in the country chosen, undoing the combination and the answers' do
      stub_resolution(resolution_body(country: 'DE'))

      patch card_country_path, params: card_parameters(pays: 'DE', combinaison: 'liste-2',
        reponses: { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } })

      expect(response.headers['Deferred-Fragment']).to eq('1')
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o).with do |request|
        query = CGI.unescape(request.uri.query)
        query.include?('codePays=DE') && query.exclude?('classificationFournisseur')
      end).to have_been_made
    end

    it 'refuses a country the list does not offer, asking nothing' do
      patch card_country_path, params: card_parameters(pays: 'XX')

      expect(response).to have_http_status(:unprocessable_content)
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o)).not_to have_been_made
    end

    it 'answers 502 where the resolution is refused' do
      stub_resolution({ code: 'service_closed' }, status: 501)

      patch card_country_path, params: card_parameters(pays: 'DE')

      expect(response).to have_http_status(:bad_gateway)
    end
  end

  describe 'PATCH /carte/v1/combinaison' do
    it 'resolves on the combination chosen, without the answers given on the previous one' do
      stub_resolution(resolution_body([card_type], [card_type(CardContractStubs::TRANSCRIPT, intitule: 'Transcript')]))

      patch card_evidence_type_list_path, params: card_parameters(combinaison: 'liste-2',
        reponses: { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } })

      expect(response.body).to include('Transcript')
      expect(a_request(:get, /classificationFournisseur/)).not_to have_been_made
    end
  end

  describe 'PATCH /carte/v1/classification_fournisseur' do
    it 'resolves again on the answers, and offers the button once the provider is named' do
      stub_resolution(resolution_body([card_type(statut: 'classification_required', fournisseur: nil,
        questions: [question])]))
      stub_resolution(resolution_body([card_type]), query: { 'classificationFournisseur' =>
        { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } } })

      patch card_provider_classification_path,
        params: card_parameters(reponses: { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } })

      expect(response.body).to include('Which university?', %(action="#{card_request_path}"))
    end
  end

  describe 'a page framed from no registered origin' do
    let(:stranger) { card_parameters(origine: 'https://ailleurs.exemple.fr', page: 'https://ailleurs.exemple.fr/x') }

    it 'is refused on every address of the card, before anything is asked of the contract' do
      stub_evidence_request
      stub_preview_confirmation
      {
        card_resume_path => :post, card_country_path => :patch, card_evidence_type_list_path => :patch,
        card_provider_classification_path => :patch, card_request_path => :post, card_state_path => :post,
        card_preview_confirmation_path => :post
      }.each do |path, verb|
        public_send(verb, path, params: stranger.merge(jeton: 'jeton', type: 'x', lignes: card_named.to_json,
          jetons: { 'e' => card_call_token('e') }))

        expect(response).to have_http_status(:unprocessable_content), path
      end
      expect(a_request(:any, /#{Regexp.escape(Settings.oots_france_url)}/)).not_to have_been_made
      expect(Card::Request.count).to eq(0)
    end
  end

  describe 'the rate of the card' do
    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      stub_const('CountsResolutions::LIMIT', 1)
      stub_resolution
    end

    it 'refuses the page past the limit, the portal keeping its field' do
      get card_path(card_parameters)
      get card_path(card_parameters)

      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers['Retry-After']).to eq('60')
      expect(response.body).to include('data-card-issue="indisponible"')
    end

    it 'counts every address of the card in one bucket' do
      get card_path(card_parameters)
      patch card_country_path, params: card_parameters(pays: 'DE')

      expect(response).to have_http_status(:too_many_requests)
    end

    it 'counts the resolutions each browser asks, the contract leaving the card uncounted' do
      patch card_country_path, params: card_parameters(pays: 'DE')
      patch card_country_path, params: card_parameters(pays: 'DE')

      expect(response).to have_http_status(:too_many_requests)
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o)).to have_been_made.once
    end
  end

  # The card is framed by third parties and carries no forgery token: what the
  # test environment switches off must stay off on the card, and on it alone.
  describe 'forgery protection' do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it 'takes no token on the card' do
      stub_resolution

      patch card_country_path, params: card_parameters(pays: 'DE')

      expect(response).to have_http_status(:ok)
    end
  end

  it 'sets no cookie, the card holding no session' do
    stub_resolution

    get card_path(card_parameters)
    patch card_country_path, params: card_parameters(pays: 'DE')

    expect(response.headers['Set-Cookie']).to be_nil
  end

  it 'follows at most as many exchanges as a card does, whatever a request names' do
    tokens = (1..30).to_h { |rank| ["aaaaaaaa-0000-4000-8000-#{rank.to_s.rjust(12, '0')}", card_call_token('x')] }

    post card_state_path, params: card_parameters(jetons: tokens)

    expect(response.body.scan('data-exchange=').size).to eq(BuildsRequestCards::FOLLOWED_AT_MOST)
  end

  it 'writes neither token in the log' do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    expect(filter.filter('jeton' => 'a', 'jetons' => { 'e' => 'b' }, 'reponses' => { 't' => { 'q' => 'c' } }))
      .to eq('jeton' => '[FILTERED]', 'jetons' => '[FILTERED]', 'reponses' => '[FILTERED]')
  end
end
