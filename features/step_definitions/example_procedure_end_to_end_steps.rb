# The example procedures walked through the live stack (OOTS-408, OOTS-409):
# the walk with `DemoBrowser`, the form and its card in Chromium
# (`LiveCardPage`), on the portal `example_portal` names.
def example_departures
  ServerAuditEvent.where(event_type: 'request_sent', evidence_requester_id: example_portal.entrance.requester_id)
    .where(id: (@journal_before.to_i + 1)..).order(:id)
end

# The form in Chromium, on the session `DemoBrowser` holds, at the address the
# walk stands on: after the preview space, the one carrying `oots_exchange`.
def live_example_form(address = example_portal.form_path)
  open_live_browser unless @live_browser
  hand_over_cookies
  visit address
  expect(page).to have_css('form[action$="/formulaire"]', wait: LiveCardPage::PATIENCE)
end

def example_card_text
  all(LiveCardPage::CARD_FRAME, minimum: 1, wait: LiveCardPage::PATIENCE)
    .map { |frame| within_frame(frame) { page.text } }.join("\n")
end

Quand("le visiteur ouvre la démarche d'exemple depuis \\/demonstration") do
  open_example_portal_from_demonstration
end

Quand('le visiteur ouvre le portail belge simulé depuis \\/demonstration') do
  @example_portal = BELGIAN_PORTAL
  open_example_portal_from_demonstration
end

def open_example_portal_from_demonstration
  @browser.visit('/demonstration')
  root = example_portal.root
  link = Nokogiri::HTML(@browser.body).css('.fr-card__title a')
    .find { |candidate| candidate['href'] == root } || raise("Aucune carte vers #{root} : #{@browser.body}")

  @browser.visit(link['href'])
end

# OOTS-409: Camille MARTIN, the identity of the mockup, typed under France
# once the identifier filled in advance is erased.
FRENCH_GRADUATE = { 'given_name' => 'Camille', 'family_name' => 'MARTIN', 'birthdate' => '1991-07-04',
                    'national_part' => '' }.freeze

Quand('le visiteur s\'identifie sur le portail belge simulé en saisissant une identité française') do
  @browser.start_identification('fake')
  @browser.choose('country', 'FR')
  @browser.enter_identity(FRENCH_GRADUATE)
  @browser.choose('consent', 'yes')
end

Alors('le visiteur arrive sur le formulaire du portail belge simulé') do
  expect(URI.parse(@browser.current_url).path).to eq(example_portal.form_path)
  expect(@browser.rows).to include('Nom' => 'MARTIN')
end

Quand('l\'usager s\'identifie sur l\'espace de prévisualisation sous la même identité française') do
  space_browser.choose('country', 'FR')
  space_browser.enter_identity(FRENCH_GRADUATE)
  space_browser.choose('consent', 'yes')
end

Quand("le visiteur s'identifie sur la démarche d'exemple avec l'identité de test {string}") do |key|
  @browser.start_identification('fake')
  @browser.choose('country', 'DK')
  @browser.choose('identity', key)
  @browser.choose('consent', 'yes')
end

Alors("le visiteur arrive sur le formulaire de la démarche d'exemple") do
  expect(URI.parse(@browser.current_url).path).to eq(example_portal.form_path)
  expect(@browser.rows).to include('Nom' => 'Sørensen')
end

Quand('le visiteur remplit le formulaire et choisit de faire récupérer son diplôme') do
  live_example_form
  select example_portal.profession_label, from: example_portal.field(:profession)
  fill_in example_portal.field(:street), with: example_portal.street
  fill_in example_portal.field(:postal_code), with: example_portal.postal_code
  fill_in example_portal.field(:city), with: example_portal.city
  choose("Je le récupère auprès d'un pays de l'Union européenne", allow_label_click: true)
  expect(page).to have_css(LiveCardPage::CARD_FRAME, wait: LiveCardPage::PATIENCE)
end

# The card opens on Belgium (OOTS-493 RG13); the gateway of the stack answers
# for France alone.
Quand('le visiteur choisit la France sur la carte du formulaire') do
  within_frame(find(LiveCardPage::CARD_FRAME, wait: LiveCardPage::PATIENCE)) do
    find("select[name='country'] option[value='FR']", wait: LiveCardPage::PATIENCE).select_option
    expect(page).to have_css(".card-request__button input[name='country'][value='FR']", visible: :all,
      wait: LiveCardPage::PATIENCE)
  end
end

Quand('le visiteur demande son diplôme sur la carte du formulaire') do
  @journal_before = ServerAuditEvent.maximum(:id).to_i
  within_frame(find(LiveCardPage::CARD_FRAME, wait: LiveCardPage::PATIENCE)) do
    find('.card-request__button button:not([disabled])', match: :first, wait: LiveCardPage::PATIENCE).click
  end
end

Alors("le journal des échanges contient le départ de la requête, envoyée par la démarche d'exemple") do
  poll_until("le journal porte le départ de la requête de la démarche d'exemple") { example_departures.exists? }
  @request_departure = example_departures.last

  expect(@request_departure.procedure_code).to eq('AM1')
end

# OOTS-409 CA16: the card left on France, the request goes to France.
Alors('le journal des échanges contient le départ de la requête, envoyée par le portail belge simulé vers la France') do
  step("le journal des échanges contient le départ de la requête, envoyée par la démarche d'exemple")

  expect(@request_departure.country_code).to eq('FR')
end

Quand('le visiteur est ramené au formulaire du portail belge simulé') do
  step("le visiteur est ramené au formulaire de la démarche d'exemple")
end

Quand("le visiteur suit le lien que la carte du formulaire lui présente vers l'espace de prévisualisation") do
  poll_until("la carte du formulaire présente le lien vers l'espace de prévisualisation") { start_link.present? }

  @start_link = start_link
  @space_browser = @browser
  @browser.follow_address(@start_link)
end

Quand("le visiteur est ramené au formulaire de la démarche d'exemple") do
  back = -> { URI.parse(@browser.current_url).path == example_portal.form_path }
  poll_until("l'espace de prévisualisation ramène le visiteur au formulaire") do
    next true if back.call

    @browser.follow_address(@start_link)
    back.call
  end

  expect(Rack::Utils.parse_query(URI.parse(@browser.current_url).query))
    .to include('oots_exchange' => @request_departure.exchange_id)
end

Alors('la carte du formulaire affiche {string}') do |text|
  address = @browser.current_url
  reloaded_at = Time.current
  live_example_form(address)
  poll_until("la carte du formulaire affiche « #{text} »") do
    next true if example_card_text.include?(text)

    if Time.current - reloaded_at > RELOAD_EVERY
      reloaded_at = Time.current
      live_example_form(address)
    end
    false
  end
end

Quand('le visiteur dépose son dossier') do
  click_button I18n.t('demonstration.example.applications.show.submit')
end

Alors('la page du dossier déposé dit que le diplôme a été récupéré par OOTS') do
  expect(page).to have_current_path(example_portal.submitted_path, wait: LiveCardPage::PATIENCE)
  expect(page).to have_css('dl.example-summary', text: I18n.t('demonstration.example.applications.submitted.retrieved'))
  expect(page).to have_css('dl.example-summary code', text: @request_departure.exchange_id)
end

Alors('le lien du diplôme récupéré ouvre le justificatif que la passerelle a reçu') do
  link = find('dl.example-summary a', text: I18n.t('demonstration.example.applications.submitted.open_diploma'))
  @browser.follow_address(URI.join(procedure_url, link[:href]).to_s)

  expect(@browser.page.status).to eq(200)
  expect(@browser.page.headers['content-disposition']).to include('inline')
  expect(@browser.page.body.to_s).not_to be_empty
end
