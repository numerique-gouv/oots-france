# The request card played in a browser, on the fake portal: the page is served
# on Capybara's own server under 127.0.0.1, and the card under `localhost` on
# the same server — two origins for the browser, one application. The contract
# the card's server calls is doubled at the HTTP boundary, on that address.

def card_origin = page.server.base_url.sub('127.0.0.1', 'localhost')

def card_frame = find('oots-justificatif iframe')

def within_card(&) = within_frame(card_frame, &)

def portal_events = find_by_id('evenements').text

Étantdonné('le contrat doublé derrière la carte de demande') do
  allow(Settings).to receive(:oots_france_url).and_return(card_origin)

  stub_code_list
  stub_oots_france_public_keys
  stub_resolution
  stub_evidence_request
  stub_exchange_state(statut: 'sent')
end

Étantdonné('un portail de test inscrit sous la démarche {string}') do |procedure_code|
  register_portal(origins: [page.server.base_url], procedures: { procedure_code => nil })
end

Étantdonné("l'échange ouvert par la carte réglé par un document") do
  stub_exchange_state(statut: 'delivered', format: 'application/pdf')
end

# The document route is not doubled: the card fetches it from this
# application, under the call token the fake portal seals, which the contract
# opens with the key the fake portal signs with.
Étantdonné("l'échange ouvert par la carte réglé par un document que la France garde") do
  stub_exchange_state(statut: 'delivered', format: 'application/pdf', documentARetirerAvant: 1.hour.from_now.iso8601)
  allow(Settings).to receive(:evidence_request_enabled?).and_return(true)

  portal_keys = 'https://portail-de-test.example/cles'
  portal_key_set = PublicKeySet.new(Settings.demo_signing_key_jwk, use: PublicKeySet::SIGNATURE)
  RequesterRegistration.register!(siret: FakePortalController::SIRET, name: 'Portail de test', jwks_url: portal_keys,
    procedures: { 'T1' => nil })
  allow(JwksFetcher).to receive(:new).and_wrap_original do |create, *arguments|
    create.call(*arguments).tap do |fetcher|
      allow(fetcher).to receive(:call).and_wrap_original do |fetch, url, **options|
        url == portal_keys ? JWT::JWK::Set.new(portal_key_set.to_h) : fetch.call(url, **options)
      end
    end
  end

  @held_document = MimePart.new(mime_type: 'text/plain', content_id: 'cid:diplome@oots',
    content: "Diplome de Jacques Martin\n".b)
  create(:exchange, :sent, exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE,
    evidence_requester_id: FakePortalController::SIRET).hold_evidence!(@held_document)
  allow(EvidenceRequest::Withdraw).to receive(:call).and_call_original
end

Étantdonné('un pays {string} qui ne déclare aucun fournisseur pour le justificatif') do |country_code|
  stub_resolution(resolution_body([card_type(statut: 'aucun_fournisseur')], country: country_code),
    query: { 'codePays' => country_code })
end

Quand("l'usager ouvre la page du portail de test") do
  visit fake_portal_path
end

Étantdonné("l'usager sur la page du portail de test") do
  visit fake_portal_path
  within_card { expect(page).to have_button(I18n.t('components.demo_request_zone.submit')) }
end

Étantdonné('la session du portail de test expirée') do
  page.driver.browser.cookies.clear
end

Quand("l'usager demande le document depuis la carte") do
  within_card { click_button I18n.t('components.demo_request_zone.submit') }
end

Quand("l'usager ouvre le document depuis la carte") do
  @document_window = window_opened_by do
    within_card { click_link I18n.t('components.demo_request_zone.open') }
  end
end

Quand("l'usager enregistre le document depuis la carte") do
  @downloads = Dir.mktmpdir
  downloads = page.driver.browser.downloads
  downloads.set_behavior(save_path: @downloads)
  downloads.await_download!(timeout: 10) { within_card { click_link I18n.t('components.card_request.download') } }
end

Quand("l'usager choisit le pays {string} dans la carte") do |country_code|
  within_card { find("select[name='pays'] option[value='#{country_code}']").select_option }
end

Alors('la carte de demande affiche {string}') do |text|
  within_card { expect(page).to have_text(text) }
end

# The two names requirement 27 of chapter 1 §2 asks for, read without the
# wording the card says off screen of every value a directory publishes.
Alors('la carte de demande nomme le justificatif {string} et son fournisseur {string}') do |evidence_type, provider|
  within_card do
    resolution = find('.requirement-card__resolution')
    expect(resolution).to have_css('.directory-value', text: evidence_type)
    expect(resolution).to have_css('.directory-value', text: provider)
  end
end

Alors("la page du portail de test n'affiche pas son champ de fichier") do
  expect(page).to have_no_field('diplome')
end

Alors('la page du portail de test affiche son champ de fichier') do
  expect(page).to have_field('diplome')
end

Alors("le contrat reçoit une demande pour l'exigence et le justificatif que la carte nomme") do
  within_card { expect(page).to have_css('[data-demo-request-block][data-exchange]') }
  expect(evidence_request_query).to include('idExigence' => CardContractStubs::CARD_REQUIREMENT,
    'idTypeJustificatif' => CardContractStubs::DIPLOMA)
end

Alors('la route de jeton du portail de test reçoit une demande de jeton du bénéficiaire') do
  expect(contract_demands.last.headers['Authorization']).to start_with('Bearer ey')
end

Alors('le formulaire du portail de test contient l\'échange ouvert dans {string}') do |name|
  field = find("input[name='#{name}']", visible: :hidden)
  expect(field.value).to eq(DemoContractStubs::ACCEPTED_EXCHANGE)
end

Alors("la page du portail de test reçoit l'événement {string}") do |name|
  expect(page).to have_css('#evenements li', text: name)
end

Alors("la page du portail de test reçoit l'événement {string} avec {string}") do |name, status|
  expect(page).to have_css('#evenements li', text: /#{Regexp.escape(name)}.*#{Regexp.escape(status)}/)
end

# A withdrawal not by the requester's server is one under a token narrowed to
# an exchange, and the route admits only the exchange the token names.
Alors("la France reçoit la demande du document sous le jeton que le portail de test scelle pour l'échange ouvert") do
  within_window(@document_window) { expect(page).to have_current_path(/\Ablob:/, url: true) }
  expect(EvidenceRequest::Withdraw).to have_received(:call)
    .with(exchange: have_attributes(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE), by_requester: false)
end

# A text and not a PDF: what a browser draws of a PDF is its viewer, which no
# step can read; the bytes and the type are what chapter 1 §4.2 keeps intact.
Alors('la nouvelle fenêtre affiche le document que la France garde') do
  within_window(@document_window) do
    expect(page).to have_text(@held_document.content.strip)
    expect(page.evaluate_script('document.contentType')).to eq(@held_document.mime_type)
  end
end

Alors("le fichier enregistré se nomme d'après l'intitulé du type de justificatif, avec l'extension du format remis") do
  expect(Dir.children(@downloads)).to eq(["#{card_type[:intitule]}.pdf"])
end

Alors('le fichier enregistré contient le document que la France garde') do
  expect(File.binread(File.join(@downloads, Dir.children(@downloads).sole))).to eq(@held_document.content)
end

Alors('le contrat ne reçoit aucune demande') do
  expect(contract_demands).to be_empty
end

DOCUMENT_ADDRESS = '*/api/v1/demandes/*/document'.freeze

def document_requests = intercepted_requests(pattern: DOCUMENT_ADDRESS)

def receive_document_on_card(**language)
  @card_locale = language.fetch(:lang, :fr)
  visit fake_portal_path(**language)
  within_card do
    click_button I18n.t('components.demo_request_zone.submit', locale: @card_locale)
    expect(page).to have_css('[data-demo-request-block][data-state="delivered"] a[download]')
  end
end

def unloaded_message = I18n.t('components.card_request.unloaded')

Étantdonné('le document reçu sur la carte de la page du portail de test') do
  receive_document_on_card
end

Étantdonné('le document reçu sur la carte de la page anglaise du portail de test') do
  receive_document_on_card(lang: 'en')
end

Étantdonné('la demande du document refusée par le statut {int}') do |status|
  document_requests.answer(status:, body: '')
end

Étantdonné('la demande du document coupée avant toute réponse') do
  document_requests.cut
end

Étantdonné('le document que la France garde effacé depuis') do
  Exchange.find_by!(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE).update!(evidence_held_until: 1.minute.ago)
end

def click_document_link(key)
  @windows_before = windows.size
  @chosen_link = I18n.t(key, locale: @card_locale)
  within_card { click_link @chosen_link }
end

Quand("l'usager ouvre le document depuis la carte sans l'obtenir") do
  click_document_link('components.demo_request_zone.open')
end

Quand("l'usager enregistre le document depuis la carte sans l'obtenir") do
  click_document_link('components.card_request.download')
end

Alors("la carte de demande offre encore d'ouvrir et d'enregistrer le document") do
  within_card do
    expect(page).to have_link(I18n.t('components.demo_request_zone.open', locale: @card_locale))
    expect(page).to have_link(I18n.t('components.card_request.download', locale: @card_locale))
  end
end

Alors("la carte de demande n'offre plus d'ouvrir ni d'enregistrer le document") do
  within_card do
    expect(page).to have_no_link(I18n.t('components.demo_request_zone.open'))
    expect(page).to have_no_link(I18n.t('components.card_request.download'))
  end
end

Alors("la carte de demande n'affiche pas {string}") do |text|
  within_card { expect(page).to have_no_text(text) }
end

# The message is said where a screen reader listens for the zone's changes, and
# showing it moves nothing: the focus stays on the link the user chose.
Alors('la carte de demande annonce le message sans ôter le focus du lien choisi') do
  within_card do
    expect(page).to have_css('[aria-live] [data-demo-request-target="unloaded"]', text: unloaded_message)
    expect(page.evaluate_script('document.activeElement.textContent').strip).to eq(@chosen_link)
  end
end

# The window opened in the gesture closes once no document came, and the
# browser reports its closing a moment later.
Alors('aucune nouvelle fenêtre ne reste ouverte') do
  page.document.synchronize do
    raise Capybara::ExpectationNotMet, "#{windows.size} fenêtres ouvertes" unless windows.size == @windows_before
  end
end

Alors("la page du portail de test ne reçoit pas l'événement {string}") do |name|
  expect(page).to have_no_css('#evenements li', text: name)
end
