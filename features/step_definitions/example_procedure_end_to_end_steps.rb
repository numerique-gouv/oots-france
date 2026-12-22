# The example procedure walked through the live stack (OOTS-408): the walk with
# `DemoBrowser`, the form and its card in Chromium (`LiveCardPage`).
EXAMPLE_ROOT = '/demonstration/diplome-etranger'.freeze

def example_form_path = "#{EXAMPLE_ROOT}/formulaire"

def example_departures
  ServerAuditEvent.where(event_type: 'request_sent', evidence_requester_id: Demo::Entrance::EXAMPLE.requester_id)
    .where(id: (@journal_before.to_i + 1)..).order(:id)
end

# The form in Chromium, on the session `DemoBrowser` holds, at the address the
# walk stands on: after the preview space, the one carrying `oots_exchange`.
def live_example_form(address = example_form_path)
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
  @browser.visit('/demonstration')
  link = Nokogiri::HTML(@browser.body).css('.fr-card__title a')
    .find { |candidate| candidate['href'] == EXAMPLE_ROOT } || raise("Aucune carte vers #{EXAMPLE_ROOT} : #{@browser.body}")

  @browser.visit(link['href'])
end

Quand("le visiteur s'identifie sur la démarche d'exemple avec l'identité de test {string}") do |key|
  @browser.start_identification('fake')
  @browser.choose('country', 'DK')
  @browser.choose('identity', key)
  @browser.choose('consent', 'yes')
end

Alors("le visiteur arrive sur le formulaire de la démarche d'exemple") do
  expect(URI.parse(@browser.current_url).path).to eq(example_form_path)
  expect(@browser.rows).to include('Nom' => 'Sørensen')
end

Quand('le visiteur remplit le formulaire et choisit de faire récupérer son diplôme') do
  live_example_form
  select I18n.t('demonstration.example.professions.nurse'), from: 'example_application_form_profession'
  fill_in 'example_application_form_street', with: '20 avenue de Ségur'
  fill_in 'example_application_form_postal_code', with: '75007'
  fill_in 'example_application_form_city', with: 'Paris'
  choose("Je le récupère auprès d'un pays de l'Union européenne", allow_label_click: true)
  expect(page).to have_css(LiveCardPage::CARD_FRAME, wait: LiveCardPage::PATIENCE)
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

Quand("le visiteur suit le lien que la carte du formulaire lui présente vers l'espace de prévisualisation") do
  poll_until("la carte du formulaire présente le lien vers l'espace de prévisualisation") { start_link.present? }

  @start_link = start_link
  @space_browser = @browser
  @browser.follow_address(@start_link)
end

Quand("le visiteur est ramené au formulaire de la démarche d'exemple") do
  back = -> { URI.parse(@browser.current_url).path == example_form_path }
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
  expect(page).to have_current_path("#{EXAMPLE_ROOT}/dossier-depose", wait: LiveCardPage::PATIENCE)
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
