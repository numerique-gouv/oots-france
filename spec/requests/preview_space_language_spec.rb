require 'rails_helper'

# The language of the preview space, read by a user who comes from the portal
# of another member state: the selector's choice, else the browser's, else
# English. The rest of the site stays in French.
RSpec.describe 'The language of the preview space' do
  let(:preview) { create(:preview_session) }
  let(:space) { preview_session_path(preview.specification.segment, preview.token) }

  def page = response.parsed_body

  def language = page.at_css('html')['lang']

  def open_space(accept_language = nil)
    identify_in_preview_space(space)
    get space, headers: { 'Accept-Language' => accept_language }.compact
  end

  # CA10
  { 'en-GB,en;q=0.9,fr;q=0.5' => 'en', 'fr-BE,fr;q=0.9,en;q=0.8' => 'fr' }.each do |header, expected|
    it "reads #{expected} under Accept-Language: #{header}" do
      open_space(header)

      expect(response).to have_http_status(:ok)
      expect(language).to eq(expected)
    end
  end

  it 'reads the page in English, the selector showing it' do
    open_space('en-GB,en;q=0.9')

    expect(page.at_css('h1').text.squish).to eq(I18n.t('preview_sessions.show.open.title', locale: :en))
    expect(page.at_css('header .fr-translate__btn').text.squish).to eq('EN - English')
  end

  # CA11
  it 'falls back on English for a language the site does not speak' do
    open_space('de-DE,de;q=0.9')

    expect(language).to eq('en')
  end

  # CA12
  it 'falls back on English without the header, where the home page stays French' do
    open_space

    expect(language).to eq('en')

    get root_path
    expect(language).to eq('fr')
  end

  # CA13
  it 'gives the selector the last word' do
    identify_in_preview_space(space)
    get space, params: { locale: 'fr' }, headers: { 'Accept-Language' => 'de-DE' }
    follow_redirect!(headers: { 'Accept-Language' => 'de-DE' })

    expect(language).to eq('fr')
  end

  it 'speaks the browser language on the page saying the link is no longer valid' do
    get preview_session_path(preview.specification.segment, 'inconnu'), headers: { 'Accept-Language' => 'fr-FR' }

    expect(response).to have_http_status(:not_found)
    expect(language).to eq('fr')
  end

  it 'tells a cache the page depends on Accept-Language' do
    open_space('fr')

    expect(response.headers['Vary']).to include('Accept-Language')
  end

  # Every address the space is served under is one an error page reads the
  # language of the space for.
  it 'covers every route of the preview space' do
    paths = Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller]
      route.path.spec.to_s.sub('(.:format)', '') if %w[preview_sessions preview_identifications].include?(controller)
    end

    expect(paths).to all(satisfy { PreviewSpaceLanguage.covers?(it) })
  end

  it 'covers nothing else' do
    elsewhere = %w[/ /previsualisation /previsualisationx/1 /previsualisation_franceconnect/retour_connexion/x /retour/x]

    expect(elsewhere.select { PreviewSpaceLanguage.covers?(it) }).to be_empty
  end
end
