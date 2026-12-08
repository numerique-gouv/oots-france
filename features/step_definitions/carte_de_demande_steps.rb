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

Alors('le contrat ne reçoit aucune demande') do
  expect(contract_demands).to be_empty
end
