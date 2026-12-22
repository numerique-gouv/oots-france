# The request card played in a browser, on the fake portal: the page is served
# on Capybara's own server under 127.0.0.1, and the card under `localhost` on
# the same server — two origins for the browser, one application. The contract
# the card calls inside the process is doubled at its address (`StubbedContract`).

def card_origin = page.server.base_url.sub('127.0.0.1', 'localhost')

Étantdonné('le contrat doublé derrière la carte de demande') do
  allow(Settings).to receive(:oots_france_url).and_return(card_origin)

  stub_code_list
  stub_oots_france_public_keys
  stub_resolution
  stub_evidence_request
  stub_exchange_state(status: 'sent')
end

Étantdonné('un portail de test inscrit sous la démarche {string}') do |procedure_code|
  register_portal(origins: [page.server.base_url], procedures: { procedure_code => nil })
end

Étantdonné('un pays {string} qui ne déclare aucun fournisseur pour le justificatif') do |country_code|
  stub_resolution(resolution_body([card_type(status: 'no_provider')], country: country_code),
    query: { 'countryCode' => country_code })
end

Étantdonné("l'usager sur la page du portail de test") do
  visit fake_portal_path
  within_card { expect(page).to have_button(I18n.t('components.card_request_zone.submit')) }
end

Quand("l'usager demande le document depuis la carte") do
  within_card { click_button I18n.t('components.card_request_zone.submit') }
end

Quand("l'usager choisit le pays {string} dans la carte") do |country_code|
  within_card { find("select[name='country'] option[value='#{country_code}']").select_option }
end

Quand("l'usager ouvre la page du portail de test qui indique le pays {string}") do |country_code|
  visit fake_portal_path(country: country_code)
end

Alors('la carte de demande affiche le pays {string}') do |country_code|
  within_card { expect(page).to have_css("select[name='country'] option[value='#{country_code}']:checked") }
end

# The document route is not doubled: the card fetches it from this
# application, under the call token the fake portal seals, which the contract
# opens with the key the fake portal signs with.
Étantdonné("l'échange ouvert par la carte réglé par un document que la France garde") do
  stub_exchange_state(status: 'delivered', format: 'application/pdf', heldUntil: 1.hour.from_now.iso8601)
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
end

Étantdonné('la session du portail de test expirée') do
  page.driver.browser.cookies.clear
end

Alors('la carte de demande affiche {string}') do |text|
  within_card { expect(page).to have_text(text) }
end

Alors("la page du portail de test n'affiche pas son champ de fichier") do
  expect(page).to have_no_field('diploma')
end

Alors('la page du portail de test affiche son champ de fichier') do
  expect(page).to have_field('diploma')
end

Alors('le formulaire du portail de test contient l\'échange ouvert dans {string}') do |name|
  field = find("input[name='#{name}']", visible: :hidden)
  expect(field.value).to eq(DemoContractStubs::ACCEPTED_EXCHANGE)
end

Alors("la page du portail de test reçoit l'événement {string} avec {string}") do |name, status|
  expect(page).to have_css('#evenements li', text: /#{Regexp.escape(name)}.*#{Regexp.escape(status)}/)
end

DOCUMENT_ADDRESS = '*/api/v1/evidence_requests/*/document'.freeze

def document_requests = intercepted_requests(pattern: DOCUMENT_ADDRESS)

def receive_document_on_card(**language)
  @card_locale = language.fetch(:lang, :fr)
  visit fake_portal_path(**language)
  within_card do
    click_button I18n.t('components.card_request_zone.submit', locale: @card_locale)
    expect(page).to have_css('[data-card-request-block][data-state="delivered"] a[download]')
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
  click_document_link('components.card_request_zone.open')
end

Quand("l'usager enregistre le document depuis la carte sans l'obtenir") do
  click_document_link('components.card_request.download')
end

Alors("la carte de demande offre encore d'ouvrir et d'enregistrer le document") do
  within_card do
    expect(page).to have_link(I18n.t('components.card_request_zone.open', locale: @card_locale))
    expect(page).to have_link(I18n.t('components.card_request.download', locale: @card_locale))
  end
end

Alors("la carte de demande n'offre plus d'ouvrir ni d'enregistrer le document") do
  within_card do
    expect(page).to have_no_link(I18n.t('components.card_request_zone.open'))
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
    expect(page).to have_css('[aria-live] [data-card-request-target="unloaded"]', text: unloaded_message)
    expect(page.evaluate_script('document.activeElement.textContent').strip).to start_with(@chosen_link)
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

Quand("l'usager ouvre la page du portail de test sous la démarche {string}") do |procedure_code|
  visit fake_portal_path(procedure: procedure_code)
end

Alors("la carte de demande n'offre pas de demander le document") do
  within_card do
    expect(page).to have_text(I18n.t('components.card_request_zone.unavailable_title'))
    expect(page).to have_no_button(I18n.t('components.card_request_zone.submit'))
  end
end

Étantdonné("le fournisseur qui demande que l'usager voie d'abord le document") do
  stub_exchange_state(status: 'preview_required', previewLocation: PREVIEW_SPACE)
  stub_preview_confirmation(previewLocation: PREVIEW_SPACE)
end

Quand('le fournisseur transmet le document') do
  stub_exchange_state(status: 'delivered', format: 'application/pdf')
end

Alors("la page du portail de test reçoit l'événement {string} avec {string} et la cause {string}") do |name, status, reason|
  expect(page).to have_css('#evenements li',
    text: /#{Regexp.escape(name)}.*"status":"#{Regexp.escape(status)}","reason":"#{Regexp.escape(reason)}"/)
end

Alors("la page du portail de test reçoit l'événement {string} avec {string}, sans {string}") do |name, status, field|
  received = /#{Regexp.escape(name)}.*"#{Regexp.escape(status)}"/
  expect(page).to have_css('#evenements li', text: received)
  expect(all('#evenements li', text: received).map(&:text).grep(/#{Regexp.escape(field)}/)).to be_empty
end
