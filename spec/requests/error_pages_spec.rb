require 'rails_helper'

# An error no action rendered itself, as a browser receives it in production:
# a page of the site's layout, in the language the address calls for.
RSpec.describe 'The error pages' do
  def page = response.parsed_body

  def language = page.at_css('html')['lang']

  def buttons = page.css('main .fr-btns-group a').map { [it.text.squish, it['href']] }

  # The errors as production shows them: the test environment raises the
  # unexpected ones and details the others.
  before do
    production = Rails.application.env_config.merge(
      'action_dispatch.show_exceptions' => :all, 'action_dispatch.show_detailed_exceptions' => false,
    )
    allow(Rails.application).to receive(:env_config).and_return(production)
  end

  describe 'an address nothing serves' do
    before { get '/nexiste-pas' }

    # CA4
    it 'answers 404 on a page of the site' do
      expect(response).to have_http_status(:not_found)
      expect(page.at_css('header.fr-header')).to be_present
      expect(page.at_css('footer.fr-footer')).to be_present
      expect(page.at_css('.fr-skiplinks a[href="#contenu"]')).to be_present
      expect(page.at_css('main#contenu h1').text).to eq('Page non trouvée')
      expect(page.at_css('main p.fr-text--sm').text).to eq('Erreur 404')
      expect(buttons).to eq([["Page d'accueil", '/'], ['Contactez-nous', 'mailto:oots@numerique.gouv.fr']])
      expect(page.at_css('title').text).to eq('Page non trouvée - OOTS-France')
      expect(language).to eq('fr')
    end

    # CA9
    it 'says nothing of a fragment' do
      expect(response.headers).not_to include('Deferred-Fragment')
    end

    # RG17: the address of the page is served by no route.
    it 'has the selector choose on the home page' do
      expect(page.css('header a.fr-translate__language').pluck('href')).to eq(['/?locale=fr', '/?locale=en'])
    end
  end

  # CA4, CA16
  it 'reads in English once English is chosen, from the page itself' do
    get '/nexiste-pas'
    get page.at_css('header a.fr-translate__language[hreflang="en"]')['href']
    follow_redirect!

    expect(response).to have_http_status(:ok)
    expect(language).to eq('en')

    get '/nexiste-pas'
    expect(language).to eq('en')
    expect(page.at_css('main h1').text).to eq('Page not found')
  end

  describe 'an unexpected error' do
    before do
      allow(Settings).to receive(:france_connect_instances).and_raise(StandardError, 'boom')
      get root_path
    end

    # CA5
    it 'answers 500 on a page of the site, with no way to the home page' do
      expect(response).to have_http_status(:internal_server_error)
      expect(page.at_css('header.fr-header')).to be_present
      expect(page.at_css('main h1').text).to eq('Erreur inattendue')
      expect(page.at_css('main p.fr-text--sm').text).to eq('Erreur 500')
      expect(buttons).to eq([['Contactez-nous', 'mailto:oots@numerique.gouv.fr']])
    end

    # CA9
    it 'says nothing of a fragment' do
      expect(response.headers).not_to include('Deferred-Fragment')
    end
  end

  # CA9: the address that sets the header, failing.
  it 'drops the fragment header of the action that failed' do
    preview = create(:preview_session)
    allow(PreviewSessionPresenter).to receive(:new).and_wrap_original do |original, *arguments, **options|
      original.call(*arguments, **options).tap do |presenter|
        allow(presenter).to receive(:offers_return?).and_return(true)
        allow(presenter).to receive(:awaiting_return?).and_raise(StandardError, 'boom')
      end
    end
    get preview_session_return_path(preview.specification.segment, preview.token)

    expect(response).to have_http_status(:internal_server_error)
    expect(response.headers).not_to include('Deferred-Fragment')
  end

  # CA7
  it 'serves a static page when the error page itself fails' do
    allow(ErrorPagesController).to receive(:action).and_return(->(_env) { raise 'boom' })
    get '/nexiste-pas'

    expect(response).to have_http_status(:internal_server_error)
    expect(page.css('link, script')).to be_empty
    expect(page.css('h1, h2').map(&:text)).to eq(['Erreur inattendue', 'Unexpected error'])
  end

  describe 'a form under an invalid CSRF token' do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    # CA6
    it 'answers 422 on a page of the site, in French on the console' do
      post admin_session_path, params: { authenticity_token: 'faux' }

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css('header.fr-header')).to be_present
      expect(page.at_css('main h1').text).to eq('Requête refusée')
      expect(page.at_css('main p.fr-text--sm').text).to eq('Erreur 422')
      expect(buttons.first).to eq(["Page d'accueil", '/'])
    end

    # CA14
    it 'speaks the language of the preview space on its address' do
      preview = create(:preview_session)
      post preview_session_choice_path(preview.specification.segment, preview.token),
        params: { authenticity_token: 'faux' }, headers: { 'Accept-Language' => 'de-DE' }

      expect(response).to have_http_status(:unprocessable_content)
      expect(language).to eq('en')
      expect(page.at_css('main h1').text).to eq('Request refused')
    end
  end

  describe 'an address of the preview space no route serves' do
    let(:address) { '/previsualisation/v2.0/un-jeton/inconnu' }

    it 'speaks the language of the browser, and says the page varies with it' do
      get address, headers: { 'Accept-Language' => 'fr-FR' }

      expect(response).to have_http_status(:not_found)
      expect(language).to eq('fr')
      expect(response.headers['Vary']).to include('Accept-Language')
    end

    it 'falls back on English' do
      get address

      expect(page.at_css('main h1').text).to eq('Page not found')
    end

    it 'gives the selector the last word' do
      cookies[:locale] = 'fr'
      get address, headers: { 'Accept-Language' => 'de-DE' }

      expect(language).to eq('fr')
    end
  end

  # The body is left out of the page, which would otherwise fail to read it
  # again.
  it 'renders the page of a 400 for a body Rails cannot read' do
    preview = create(:preview_session)
    post preview_session_choice_path(preview.specification.segment, preview.token),
      params: '{', headers: { 'Content-Type' => 'application/json' }

    expect(response).to have_http_status(:bad_request)
    expect(page.css('h1').map(&:text)).to eq(['Request refused'])
  end

  # CA14: outside the preview space, the rest of the site's language.
  it 'stays in French elsewhere whatever the browser asks' do
    get '/nexiste-pas', headers: { 'Accept-Language' => 'de-DE' }

    expect(language).to eq('fr')
  end

  it 'renders the page of a 400 for parameters Rails refuses, outside the requester contract' do
    get '/retour/x?a=1&a[b]=2'

    expect(response).to have_http_status(:bad_request)
    expect(page.at_css('main h1').text).to eq('Requête refusée')
    expect(page.at_css('main p.fr-text--sm').text).to eq('Erreur 400')
  end

  # CA8
  describe 'a request that does not accept HTML' do
    ['/nexiste-pas', '/api/v1/inconnu'].each do |address|
      it "keeps Rails' answer on #{address}" do
        get address, headers: { 'Accept' => 'application/json' }

        expect(response).to have_http_status(:not_found)
        expect(response.parsed_body).to eq('status' => 404, 'error' => 'Not Found')
      end
    end

    it 'leaves the refusals of the requester contract as they are' do
      post '/api/v1/evidence_requests', headers: { 'Accept' => 'text/html' }

      expect(response.media_type).to eq('application/json')
      expect(response.parsed_body).to include('code', 'error')
    end
  end
end
