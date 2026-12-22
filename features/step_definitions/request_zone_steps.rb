# The demonstration procedure plays every requirement in a request card, which
# the loader frames from another origin (`features/support/demo_cards.rb`): what
# a card says, offers and sends is read and done inside its frame.

# The addresses of the card's zone: the button posts to one, and the waiting
# re-asks the other. Both are intercepted under one pattern, which is the whole
# reason it names neither — one scenario is about a click whose own answer is
# lost being retried as a reading, and telling the two apart is what it has to
# prove.
ZONE_ADDRESS = '*/card/v1/*'.freeze
CLICK_PATH = '/card/v1/request'.freeze
READING_PATH = '/card/v1/state'.freeze

# The address a card's list posts the chosen country to.
COUNTRY_ADDRESS = '*/card/v1/country*'.freeze

# The address a card's list posts the chosen evidence type to.
EVIDENCE_TYPE_LIST_ADDRESS = '*/card/v1/evidence_type_list*'.freeze

# The two evidence types Austria publishes for « (TEST) Test Requirement », in
# `eb_evidence_types_at`, by the title the list shows: what the contract
# receives is the identifier, and a scenario names the document.
AUSTRIAN_TYPES = {
  'Test Evidence Austria (AT)' => 'cb10c17a-8d2a-40af-bb77-e797182280bf',
  'Austrian Test Evidence Type without Reauthentication' => '198ab7cc-8571-451d-9727-4be8ed221951',
}.freeze

# The card of one requirement, inside its frame.
CARD = '.requirement-card'.freeze

# The documents page, in either line of the walk.
DOCUMENTS_PAGE = %r{\A/admin/demo/v\d\.\d/T1/documents\z}

# Where a card names its country: its list, or the box of a card following a
# request, which offers none.
NAMED_COUNTRY = 'select[name=country] option:checked, .fr-card__desc .country-tag'.freeze

# What the foot of a card says under the questions of the Data Service
# Directory: the document and its provider, or the refusal standing in for them.
RESOLUTION = '.requirement-card__actions [data-card-card-target="resolution"]'.freeze

# What an answer replaces, and what says which outcome is on screen.
BODY = '.card-request__body'.freeze

# Set on the waiting by the scenario and read back after an answer: `innerHTML`
# replaced takes it with it, a `splice` that abstains leaves it. A `data-`
# nothing in the application reads, and not the `data-outcome` the controller
# compares.
MARK = 'the-same-waiting'.freeze

# Set on the window of the page when it is arrived at, and read back to say the
# page was not navigated away from: a reload loses it.
PAGE_MARK = 'not-reloaded'.freeze

# The element an answer never replaces — it carries the controller and the
# announced region — and the one the zone's contents live inside.
ZONE = '.card-request'.freeze

# Set on that element, and read back after an answer has changed the zone:
# `innerHTML` replaced leaves the element, `outerHTML` would take it away along
# with what announces it.
ZONE_MARK = 'the-same-zone'.freeze

# What the zone leaves between two readings. Waited past, to say that no other
# one went out — the absence of a request cannot be waited *for*.
INTERVAL = 2

# How many answers in a row the zone may fail to get before it says so, and so
# how long giving up takes: three readings an interval apart, which is longer
# than `Capybara.default_max_wait_time` and has to be said here.
ATTEMPTS = 3
GIVING_UP = INTERVAL * (ATTEMPTS + 2)

# The two requirements `eb_requirements_t1_fr` publishes, in the order the page
# renders their cards — which is how a scenario names the one it clicks, the
# doubled directories answering both with the same evidence type and the same
# provider.
REQUIREMENTS = { 'première' => 'ffffffff-ffff-ffff-ffff-ffffffffffff',
                 'seconde' => '2d21a531-d30e-4e30-9e5e-b53d6aedb30b' }.freeze

# The requirements the catalogue offers to add a card for, by the name the list
# shows: a card is found on the page by the anchor its requirement gives it.
CATALOGUE = { '(TEST) Test Requirement 2' => 'ffffffff-ffff-ffff-ffff-ffffffffffff' }.freeze

# The exchange the contract opens for the second requirement, so that two clicks
# are two exchanges rather than one read twice.
SECOND_EXCHANGE = 'aaaaaaaa-0000-4000-8000-000000000002'.freeze

Étantdonné('les annuaires et le contrat de la démarche doublés') do
  # First of all, and not by taste: the host the browser reaches the procedure
  # under is the one FranceConnect+ sends it back to, and
  # `Settings.oots_france_url`, which FranceConnect+ pins and the procedure
  # then moves there, is the root every double of the contract below is
  # mounted on.
  browse_demo_under_localhost
  stub_browser_france_connect
  serve_demo_under_localhost

  stub_code_list
  stub_directory_resolution
  stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_fr')
  stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fi')
  stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fi')
  stub_oots_france_public_keys
  stub_evidence_request
  stub_exchange_state(status: 'pending')
end

# The whole European flow as the browser walks it: the departure is clicked, the
# authorization endpoint sends the browser back, and the return is accepted on a
# `state` and a `nonce` this scenario never wrote.
Étantdonné("l'usager identifié sur la page des justificatifs") do
  visit admin_demo_root_path
  click_link 'OOTS 2.0'
  find("a[href='#{admin_demo_home_path(version: 'v2.0', procedure: 'T1')}']").click
  sign_in_with('fake')

  within_card { expect(page).to have_button(press_label) }
  mark_the_page
end

# A new identification, in a journey opened under the other line: the Austrian
# access point announces `oots-edm:v1.2` and not `v2.0`.
Étantdonné("l'usager identifié sur la page des justificatifs d'un parcours en 1.2") do
  identify_in_line_1_2
end

# Doubled after the `Contexte`, so that WebMock prefers these for Austria, and
# with Austria named in the code list as the scenarios name it — the page is
# asked for again, so that the card's list of countries carries that name.
Étantdonné("l'Autriche publiant deux types de justificatif pour l'exigence de la carte") do
  stub_code_list(countries: CodeListStubs::DEFAULT_COUNTRIES.merge('AT' => 'Autriche (l’)'),
    country_names: CodeListStubs::DEFAULT_COUNTRY_NAMES.merge('AT' => 'Austria'))
  stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_at', country: 'AT')
  AUSTRIAN_TYPES.each_value do |uuid|
    stub_directory('dsd', 'dataservices-by-evidencetype', "dsd_data_services_at_#{uuid[0, 8]}",
      evidence_type: austrian_type_id(uuid))
  end

  reload_the_page
end

# What the Data Service Directory answers a country with no service for that
# type: the `DSD:ERR:0001` captured for France, whose signature covers the body
# alone and so holds for any query.
Étantdonné('aucun fournisseur publié en Autriche pour {string}') do |title|
  stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_no_service_fr',
    evidence_type: austrian_type_id(AUSTRIAN_TYPES.fetch(title)))
end

Étantdonné('le choix de la combinaison répondu en {string} sans l\'en-tête "Deferred-Fragment", puis coupé, devant le navigateur') do |status|
  combination_requests.answer(status: status.to_i, body: BAD_GATEWAY_PAGE).cut
end

Quand('le choix suivant de la combinaison est coupé devant le navigateur') do
  combination_requests.cut
end

# The first choice's answer held while the next choice is made, then the next
# one cut: the answer arrives after the list has already moved on.
Étantdonné('le choix de la combinaison retenu, puis le suivant coupé, devant le navigateur') do
  combination_requests.hold.cut
end

Quand('le choix retenu de la combinaison est libéré') do
  combination_requests.release
end

Étantdonné('la soumission de la demande retenue devant le navigateur') do
  zone_requests.hold
end

# The procedure rests on two requirements here where the `Contexte` doubles one,
# and the page is asked for again so that a card stands on it for each.
Étantdonné('les deux exigences de la démarche affichées') do
  stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_t1_fr')
  stub_evidence_request_for(REQUIREMENTS.fetch('seconde'), SECOND_EXCHANGE)
  stub_exchange_state(SECOND_EXCHANGE, status: 'pending')

  visit admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

  await_cards(REQUIREMENTS.size)
  mark_the_page
end

# An answer this application never wrote, then none at all: the two ways a
# choice gets nothing the card can splice.
Étantdonné('le choix du pays répondu en {string} sans l\'en-tête "Deferred-Fragment", puis coupé, devant le navigateur') do |status|
  country_requests.answer(status: status.to_i, body: BAD_GATEWAY_PAGE).cut
end

# Planned after the choices already made: the double treats requests in order.
Quand('le choix suivant du pays est coupé devant le navigateur') do
  country_requests.cut
end

Étantdonné('le choix du pays retenu, puis le suivant coupé, devant le navigateur') do
  country_requests.hold.cut
end

Quand('le choix retenu du pays est libéré') do
  country_requests.release
end

Étantdonné('le choix du pays retenu devant le navigateur') do
  country_requests.hold
end

Étantdonné('le choix du pays retenu deux fois devant le navigateur') do
  country_requests.hold.hold
end

Étantdonné('le choix de la combinaison retenu devant le navigateur') do
  combination_requests.hold
end

Quand('la réponse suivante aux questions est retenue devant le navigateur') do
  answer_requests.hold
end

Quand('la réponse retenue aux questions est libérée') do
  answer_requests.release
end

# The card read in English: the selector of the header, whose choice a cookie
# keeps, and the page asked for again so that its cards carry the language.
Étantdonné('la page des justificatifs affichée en anglais') do
  visit admin_demo_documents_path(version: 'v2.0', procedure: 'T1', ChosenLanguage::PARAMETER => 'en')
  await_cards
  mark_the_page
end

# Media emulated on the page and every frame it holds, the card being one.
Étantdonné('un navigateur qui demande de réduire les animations') do
  page.driver.browser.page.command('Emulation.setEmulatedMedia',
    features: [{ name: 'prefers-reduced-motion', value: 'reduce' }])
end

# Whatever the language: the country is chosen by its code, which the list
# shows in every language.
Quand("l'usager choisit le pays {string} dans la liste des pays de la carte") do |code|
  within_card { find("[data-card-card-target~='countrySelect'] option[value='#{code}']").select_option }
end

# The waiting stands in the card, its circle hidden from the assistive
# technologies, which hear the sentence through the status region.
Alors('la carte affiche la mise à jour {string}') do |sentence|
  within_card do
    waiting = find("#{CARD} [data-card-card-waiting]", text: sentence)
    expect(waiting).to have_css('.card-request__spinner[aria-hidden="true"]', visible: :all)
  end
end

Alors('la carte affiche la mise à jour {string} à la place de ce que nomme la ligne') do |sentence|
  within_card do
    expect(page).to have_css(
      "#{CARD} .requirement-card__line [data-card-card-waiting] + [data-card-card-target~='resolution'][hidden]",
      visible: :all,
    )
    expect(find("#{CARD} .requirement-card__line [data-card-card-waiting]")).to have_text(sentence)
  end
end

Alors("la carte n'affiche plus de mise à jour") do
  within_card { expect(page).to have_no_css('[data-card-card-waiting]', visible: :all) }
end

Alors('la liste des pays de la carte a gardé le focus') do
  within_card do
    expect(page.evaluate_script('document.activeElement.id')).to eq(find_field(country_label)[:id])
  end
end

Alors("la région d'annonce de la carte est un message de statut") do
  within_card { expect(page).to have_css('[data-card-card-target="status"][role="status"]', visible: :all) }
end

# The animation the stylesheet gives the circle, as the browser computed it.
Alors('le cercle de la mise à jour bat au lieu de tourner') do
  within_card do
    animation = page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-card-card-waiting] .card-request__spinner')).animationName",
    )
    expect(animation).to eq('card-request-pulse')
  end
end

# Both clicks held before either is answered: the second leaves while the first
# is still out, which is the race itself.
Étantdonné('les soumissions des deux cartes retenues devant le navigateur') do
  zone_requests.hold.hold
end

Étantdonné('la soumission de la demande et les deux requêtes suivantes coupées devant le navigateur') do
  zone_requests.cut.cut.cut
end

# Clicked and answered before anything is planned for what follows: the zone
# schedules its first reading on that answer, so a treatment armed any earlier
# would meet the submission instead.
Étantdonné('une demande en cours') do
  within_card do
    click_button press_label
    expect(page).to have_text(I18n.t('components.card_request_zone.loading'))
  end
  wait_until_registered
  mark_the_waiting
end

Étantdonné('la première interrogation laissée passer, la deuxième retenue devant le navigateur') do
  zone_requests.pass.hold
end

Étantdonné('la première interrogation coupée, la deuxième répondue sans l\'en-tête "Deferred-Fragment" devant le navigateur') do
  zone_requests.cut.answer(status: 502, body: BAD_GATEWAY_PAGE)
end

Étantdonné('les trois interrogations suivantes coupées devant le navigateur') do
  zone_requests.cut.cut.cut
end

Quand("l'usager clique sur {string}") do |label|
  within_card { click_button label }
end

Quand("l'usager clique sur le bouton de la {word} carte") do |rank|
  within_card(rank_of(rank)) { click_button press_label }
end

# The option is named as the list shows it, flag aside: the flag is an emoji the
# label begins with, and a scenario spells the country, not its picture.
#
# Focused first, as a user's choice is: the list is to keep the focus while the
# card waits for the answer.
Quand("l'usager choisit {string} dans la liste des pays de la carte") do |country|
  within_card do
    field = find_field(country_label)
    field.execute_script('this.focus()')
    field.find('option', text: country).select_option
  end
end

Quand("l'usager choisit {string} dans la liste des pays de la {word} carte") do |country, rank|
  within_card(rank_of(rank)) { find_field(country_label).find('option', text: country).select_option }
end

Quand("l'usager choisit {string} dans la liste des combinaisons de la carte") do |title|
  within_card do
    awaiting_the_card_answer(find_field(combination_label)) { |field| field.find('option', exact_text: title).select_option }
  end
end

# The answer is held by an earlier step: waiting for it here would never end.
Quand("l'usager choisit {string} dans la liste des combinaisons de la carte, sans attendre la réponse") do |title|
  within_card { find_field(combination_label).find('option', exact_text: title).select_option }
end

# The second choice is made while the first is still out, so nothing is waited
# on: the step that waits would wait on the held request.
Quand("l'usager choisit {string} puis, sans attendre la réponse, {string} dans la liste des combinaisons de la carte") do |first, second|
  within_card do
    field = find_field(combination_label)
    field.find('option', exact_text: first).select_option
    field.find('option', exact_text: second).select_option
  end
end

Quand('la soumission retenue est libérée') do
  zone_requests.release
end

# In the order they were clicked, which the double holds them in: the second
# answer is then the one that comes back last.
Quand("les deux soumissions retenues sont libérées dans l'ordre des clics") do
  2.times { zone_requests.release }
end

Quand("l'interrogation retenue est libérée") do
  zone_requests.release
end

# Blocks until the browser has asked, which is what makes the next assertion
# about a request that has actually gone out rather than one that may yet.
Quand('la zone interroge son adresse') do
  zone_requests.held
end

Quand('deux interrogations de suite n\'obtiennent aucune réponse exploitable') do
  wait_until_seen(2)
end

Quand('le fournisseur refuse la demande') do
  stub_exchange_state(status: 'failed', edmErrorCode: 'EDM:ERR:0003')
end

# The contract publishes the exchange `delivered`: the evidence went to the
# procedure, which keeps nothing of it, and the card says it arrived.
Quand('le justificatif est remis') do
  stub_exchange_state(status: 'delivered', format: 'application/pdf')
end

Quand("l'usager recharge la page des justificatifs") do
  reload_the_page
end

# The one thing the server cannot say, so the one the browser says of itself.
# Waited for rather than asserted: three readings two seconds apart is what
# precedes it.
Quand('la zone renonce à joindre le service') do
  # `normalize_ws`: the wording places a link mid-sentence, so the rendering
  # breaks it over three lines where the translation has one.
  within_card { expect(page).to have_text(disconnected_sentence, wait: GIVING_UP, normalize_ws: true) }
end

# The link reloads the card, the frame being all of the page it belongs to.
Quand("l'usager suit le lien {string}") do |label|
  within_card { click_link label }
end

Alors("la zone annonce qu'elle attend") do
  within_card do
    expect(page).to have_text(I18n.t('components.card_request_zone.loading'))
    expect(page).to have_css("#{BODY}[data-outcome='pending']", visible: :all)
  end
  mark_the_waiting
end

Alors("la zone de la {word} carte annonce qu'elle attend") do |rank|
  within_card(rank_of(rank)) do
    expect(page).to have_text(I18n.t('components.card_request_zone.loading'))
    expect(page).to have_css("#{BODY}[data-outcome='pending']", visible: :all)
  end
end

# Each on the request its own click opened, whichever answer came back last:
# what the page resumes a card on is read from the register, under the journey
# and the card, and a click writes nothing a neighbour could overwrite.
#
# The register is waited on first, and not out of caution: the zone announces
# its waiting the instant the button is clicked, before any answer has come
# back, so the screen alone would let this step pass over a submission still in
# flight — and the reload that follows would then resume one card only.
Alors("les deux zones annoncent qu'elles attendent") do
  wait_until_registered(REQUIREMENTS.size)

  REQUIREMENTS.size.times do |rank|
    within_card(rank) do
      expect(page).to have_css("#{BODY}[data-outcome='pending']", visible: :all)
      expect(page).to have_text(I18n.t('components.card_request_zone.loading'))
    end
  end
end

Alors('la zone annonce toujours la même attente') do
  within_card do
    expect(page).to have_text(I18n.t('components.card_request_zone.loading'))
    expect(page).to have_css("#{BODY}[data-scenario-mark='#{MARK}']", visible: :all)
  end
end

# Neither of its two labels: asking again after a refusal is the same button
# under another word, and giving up offers neither.
Alors('la page n\'affiche aucun bouton de demande') do
  card_frames(minimum: 1).each do |frame|
    within_frame(frame) do
      expect(page).to have_no_button(I18n.t('components.card_request_zone.submit'))
      expect(page).to have_no_button(I18n.t('components.card_request_zone.retry'))
    end
  end
end

Alors('la page affiche le bouton {string}') do |label|
  within_card { expect(page).to have_button(label, exact: true) }
end

Alors('la page affiche le lien {string}') do |label|
  within_card { expect(page).to have_link(label) }
end

Alors('la page des justificatifs est toujours affichée') do
  expect(page).to have_current_path(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
end

# Chapter-free and structural: the element that holds the announced region is
# the one an answer must not replace, and a zone rebuilt whole would lose it
# along with the controller that keeps asking.
Alors("la zone n'a pas été remplacée, seulement son contenu") do
  within_card { expect(page).to have_css("#{ZONE}[data-scenario-zone='#{ZONE_MARK}']", visible: :all) }
end

Alors("la page des justificatifs n'a pas été rechargée") do
  expect(page).to have_current_path(DOCUMENTS_PAGE, ignore_query: true)
  expect(page.evaluate_script('window.pageMark')).to eq(PAGE_MARK)
end

Alors("le contrat n'a reçu aucune demande") do
  expect(contract_demands).to be_empty
end

# Waited for: releasing the submission hands it on asynchronously, so the
# demand reaches the contract after this step has begun.
Alors('le contrat a reçu la demande') do
  wait_until('Le contrat n\'a reçu aucune demande.') { contract_demands.any? }
end

# In its list of countries, or, on a card that follows a request and offers
# none, in the box that stands in its place.
Alors('la carte nomme le pays {string}') do |country|
  within_card { expect(find(CARD)).to have_css(NAMED_COUNTRY, text: country) }
end

Alors('la {word} carte nomme le pays {string}') do |rank, country|
  within_card(rank_of(rank)) { expect(find(CARD)).to have_css(NAMED_COUNTRY, text: country) }
end

Alors("la carte n'offre pas de liste des pays") do
  within_card { expect(find(CARD)).to have_no_field(country_label) }
end

# The two names requirement 27 of chapter 1 §2 has shown before any request,
# each marked as published by the directories.
Alors('la carte nomme le type {string} et le fournisseur {string}') do |type, provider|
  named = "#{RESOLUTION} .directory-value"

  within_card do
    expect(find(CARD)).to have_css("#{named}:first-of-type", text: /\A#{Regexp.escape(type)}/)
    expect(find(CARD)).to have_css(named, text: /\A#{Regexp.escape(provider)}/)
  end
end

Alors('la carte ne nomme aucun fournisseur') do
  within_card { expect(find(CARD)).to have_no_css("#{RESOLUTION} .directory-value") }
end

Alors('la liste des combinaisons de la carte affiche {string}') do |title|
  within_card { expect(find_field(combination_label)).to have_css('option:checked', exact_text: title) }
end

Alors('la liste des combinaisons de la carte offre {string} puis {string}') do |first, second|
  within_card do
    offered = find_field(combination_label).all('option').map(&:text).reject { |text| text == combination_prompt }

    expect(offered).to eq([first, second])
  end
end

Alors("la liste des combinaisons de la carte n'offre plus {string}") do |title|
  within_card { expect(find_field(combination_label)).to have_no_css('option', exact_text: title) }
end

Alors("la carte n'offre pas de liste des combinaisons") do
  within_card { expect(find(CARD)).to have_no_field(combination_label) }
end

Alors('le contrat a reçu la demande pour le type {string}') do |title|
  asked = austrian_type_id(AUSTRIAN_TYPES.fetch(title))

  wait_until("Le contrat n'a reçu aucune demande pour le type #{title}.") do
    contract_demands.any? { |demand| demand_body(demand)['evidenceTypeId'] == asked }
  end
end

# The sentence stands beside the list, in the group the DSFR puts in its error
# state; its link breaks the rendering over several lines.
Alors('la carte affiche {string}') do |sentence|
  within_card do
    expect(page).to have_css("#{CARD} .fr-select-group--error .fr-error-text", text: sentence, normalize_ws: true)
  end
end

Alors('la liste des pays de la carte affiche {string}') do |country|
  within_card { expect(find_field(country_label)).to have_css('option:checked', text: country) }
end

Alors('la liste des pays de la carte est désactivée') do
  within_card { expect_list(country_label, disabled: true) }
end

Alors('la liste des pays de la carte est active') do
  within_card { expect_list(country_label, disabled: false) }
end

Alors('la liste des pays de la {word} carte est désactivée') do |rank|
  within_card(rank_of(rank)) { expect_list(country_label, disabled: true) }
end

Alors('la liste des pays de la {word} carte est active') do |rank|
  within_card(rank_of(rank)) { expect_list(country_label, disabled: false) }
end

Alors('la liste des combinaisons de la carte est désactivée') do
  within_card { expect_list(combination_label, disabled: true) }
end

Alors('la liste des combinaisons de la carte est active') do
  within_card { expect_list(combination_label, disabled: false) }
end

# The region a screen reader hears, which no eye sees: read in the card as the
# assistive technologies read it, hidden or not.
Alors('la carte annonce {string}') do |sentence|
  within_card { expect(page).to have_css('[data-card-card-target="status"]', text: sentence, visible: :all) }
end

Alors('la {word} carte annonce {string}') do |rank, sentence|
  within_card(rank_of(rank)) do
    expect(page).to have_css('[data-card-card-target="status"]', text: sentence, visible: :all)
  end
end

Alors('la carte {string} annonce {string}') do |name, sentence|
  within_added_card(name) do
    expect(page).to have_css('[data-card-card-target="status"]', text: sentence, visible: :all)
  end
end

Alors('le contrat a reçu la demande pour le pays {string}') do |code|
  wait_until("Le contrat n'a reçu aucune demande pour le pays #{code}.") do
    contract_demands.any? { |demand| demand_body(demand)['countryCode'] == code }
  end
end

# Asked before the held submission is released, which is what it proves: the
# second click does not wait on the first answer.
Alors('le contrat a reçu la demande de la {word} carte') do |rank|
  asked = requirement_uri(REQUIREMENTS.fetch(rank))

  wait_until("Le contrat n'a reçu aucune demande pour la #{rank} exigence.") do
    contract_demands.any? { |demand| demand_body(demand)['requirementId'] == asked }
  end
end

# One reading at a time: an absence is waited past rather than waited for, so
# the interval is let by and what went out is counted again.
Alors('aucune autre interrogation ne part') do
  gone = zone_requests.seen.size
  sleep INTERVAL + 1

  expect(zone_requests.seen.size).to eq(gone)
end

# What a lost click is retried as. Chapter 4.4 §4.1 makes a click a new request
# — « a new unique request MUST be issued » — so sending it again would open a
# second exchange while the first is still under way; reading the state of the
# zone is free to be repeated.
Alors('les essais qui suivent la soumission sont des interrogations') do
  wait_until_seen(3)
  attempts = zone_requests.seen.map { |request| URI(request[:url]).path }

  expect(attempts.first).to eq(CLICK_PATH)
  expect(attempts.drop(1).uniq).to eq([READING_PATH])
end

# The whole catalogue of the Evidence Broker, asked with no procedure, beside
# the one requirement the procedure of the journey rests on — which the double
# of the context answers to both questions alike.
Étantdonné("le catalogue de l'Evidence Broker offert sous les cartes de la démarche") do
  stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_catalogue')
  body, headers = common_services_answer('eb_requirements_fr')
  stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
    .with(query: hash_including('queryId' => a_string_including('requirements-by-procedure'), 'procedure-id' => 'T1'))
    .to_return(body:, headers:)

  visit admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
  await_cards
  mark_the_page
end

# Found as a reader finds it, by typing its name in the opened section, and
# added by the button of its row. Only the added card is marked: the page and
# the cards already there keep the marks they had, which a reload would lose.
Quand("l'usager ajoute la carte {string}") do |name|
  add_card(name)
end

# Added in a second window of the same browser, which shares the session and
# so the journey, while the first one keeps the page it showed.
Étantdonné('la carte {string} ajoutée depuis un autre onglet') do |name|
  address = current_url
  other = open_new_window
  within_window(other) do
    visit address
    await_cards
    add_card(name)
  end
  other.close
end

# Clicked and left at that: what the click leads to is the next step's to say.
Quand("l'usager clique sur « Ajouter » dans la ligne {string}") do |name|
  add_button(name).click
end

Alors('la page des justificatifs a été rechargée') do
  wait_until('La page des justificatifs n\'a pas été rechargée.') { reloaded? }
end

Alors('la page affiche une seule carte {string}') do |name|
  expect(page).to have_css(added_card_selector(name), count: 1)
end

Alors("l'adresse de la page contient l'ancre de l'exigence {string}") do |name|
  expect(page.evaluate_script('window.location.hash')).to eq(added_card_selector(name))
end

Alors("aucune ligne de la liste des exigences à ajouter n'est en attente") do
  expect(page).to have_css('#exigences-a-ajouter > li', visible: :all, minimum: 1)
  expect(page).to have_no_css('#exigences-a-ajouter .pending-change, #exigences-a-ajouter [aria-busy]', visible: :all)
end

Alors("la page n'affiche aucune carte") do
  expect(page).to have_no_css('#cartes > *')
end

Alors("la page ne propose pas d'ajouter une carte") do
  expect(page).to have_no_button(I18n.t('admin.demo.documents.show.add.heading'))
end

# Each card keeps the mark it was given when it came into the page: the page
# and its cards were marked on arrival, and a card added since on its adding.
Alors("les cartes déjà affichées n'ont pas été rechargées") do
  expect(page.evaluate_script('window.pageMark')).to eq(PAGE_MARK)
  card_frames(minimum: 1).each do |frame|
    within_frame(frame) { expect(page).to have_css("#{ZONE}[data-scenario-zone='#{ZONE_MARK}']", visible: :all) }
  end
end

Quand("l'usager choisit {string} dans la liste des pays de la carte {string}") do |country, name|
  within_added_card(name) { find_field(country_label).find('option', text: country).select_option }
end

Quand("l'usager clique sur le bouton de la carte {string}") do |name|
  within_added_card(name) { click_button press_label }
end

Quand("l'usager retire la carte {string}") do |name|
  await_registered_exchanges
  within(added_card_selector(name)) { click_button I18n.t('admin.demo.documents.card.remove') }
end

# The cross stands outside the frame, above it: the card, served from another
# origin, knows nothing of having been added.
Alors('la carte {string} se tient sous celles de la démarche, avec le bouton {string}') do |name, label|
  cards = all('div[id^="exigence-"]', minimum: 2)

  expect(cards.last[:id]).to eq("exigence-#{CATALOGUE.fetch(name)}")
  expect(cards.last).to have_button(label)
  expect(cards.first).to have_no_button(label)
end

Alors('la carte {string} nomme le pays {string}') do |name, country|
  within_added_card(name) { expect(find(CARD)).to have_css(NAMED_COUNTRY, text: country) }
end

Alors("la page n'affiche pas la carte {string}") do |name|
  expect(page).to have_no_css(added_card_selector(name))
end

# Asked while the reload tears down the page the script runs in: the context
# destroyed is a page not reloaded yet.
def reloaded?
  page.evaluate_script('window.pageMark === undefined && document.readyState === "complete"')
rescue Ferrum::NoExecutionContextError, Ferrum::ExecutionContextDestroyedError
  false
end

def add_card(name)
  open_addition
  search_requirement(name)
  add_button(name).click

  expect(page).to have_css("#{added_card_selector(name)} iframe")
  await_cards
  within_added_card(name) { mark_the_zone }
end

def add_button(name)
  find("#exigences-a-ajouter button[aria-label=\"#{I18n.t('admin.demo.documents.addable_requirement.action', name:)}\"]")
end

def added_card_selector(name) = "#exigence-#{CATALOGUE.fetch(name)}"

# Left as it is when already open: the heading's button folds it again.
def open_addition
  heading = find_button(I18n.t('admin.demo.documents.show.add.heading'))
  heading.click if heading['aria-expanded'] == 'false'
  await_unfolded(heading['aria-controls'])
end

# A DSFR section slides its contents down for three tenths of a second as it
# opens. A click aimed at one of its buttons meanwhile is aimed where the button
# was: it lands on whatever has slid there, its own row as often as not, and
# sends nothing.
def await_unfolded(section)
  wait_until("La section #{section} ne s'est pas dépliée.") do
    page.evaluate_script(<<~JS)
      (() => {
        const section = document.getElementById('#{section}')
        return section.classList.contains('fr-collapse--expanded') && !section.classList.contains('fr-collapsing') &&
          section.getAnimations({ subtree: true }).length === 0
      })()
    JS
  end
end

def search_requirement(terms) = fill_in(I18n.t('admin.demo.documents.show.add.search'), with: terms)

def requirements_to_add = all('#exigences-a-ajouter > li .entry__name').map(&:text)

def within_added_card(name, &) = within_frame(find("#{added_card_selector(name)} iframe"), &)

# The requirement the context publishes for the procedure, and the evidence
# type Finland publishes for it, which the doubled directories answer France
# with too.
CONTEXT_REQUIREMENT = '00000000-0000-0000-0000-000000000000'.freeze
CONTEXT_TYPE = 'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FI/19f0783e-7cdc-4146-9ff9-e331514ffb74'.freeze

# The contract opens the document under the call token it verifies with the
# keys the registration of the procedure names, which this deployment
# publishes for it — at an address of the stack the browser's server cannot
# reach here, so served by WebMock with the same key.
Quand('le justificatif est remis et gardé par la France') do
  registration = RequesterRegistration.find_by!(siret: Demo::Entrance::CONSOLE.requester_id)
  stub_request(:get, registration.jwks_url)
    .to_return(body: PublicKeySet.new(Settings.demo_signing_key_jwk, use: PublicKeySet::SIGNATURE).to_h.to_json,
      headers: { 'Content-Type' => 'application/json' })

  @held_document = MimePart.new(mime_type: 'text/plain', content_id: 'cid:diplome@oots',
    content: "Diplome de Freja Marie Sorensen\n".b)
  create(:exchange, :sent, exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE,
    evidence_requester_id: Demo::Entrance::CONSOLE.requester_id).hold_evidence!(@held_document)
  allow(EvidenceRequest::Withdraw).to receive(:call).and_call_original

  stub_exchange_state(status: 'delivered', format: 'application/pdf', heldUntil: 1.hour.from_now.iso8601)
end

Quand("l'usager ouvre le document depuis la carte") do
  @document_window = window_opened_by do
    within_card { click_link I18n.t('components.card_request_zone.open') }
  end
end

Quand("l'usager enregistre le document depuis la carte") do
  @downloads = Dir.mktmpdir
  downloads = page.driver.browser.downloads
  downloads.set_behavior(save_path: @downloads)
  downloads.await_download!(timeout: 10) { within_card { click_link I18n.t('components.card_request.download') } }
end

# Only what the identification left in the browser, the agent's session
# untouched: the token route then finds no identity to seal.
Étantdonné("l'identité de l'usager effacée du navigateur") do
  Demo::Entrance::CONSOLE.cookies.each { |name| page.driver.browser.cookies.remove(name: name.to_s, domain: 'localhost') }
end

Alors("le contrat reçoit une demande pour l'exigence et le justificatif que la carte nomme") do
  wait_until("Le contrat n'a reçu aucune demande.") { contract_demands.any? }
  expect(evidence_request_query).to include('requirementId' => requirement_uri(CONTEXT_REQUIREMENT),
    'evidenceTypeId' => CONTEXT_TYPE)
end

Alors("cette demande contient un jeton du bénéficiaire généré par la démarche de démonstration sur l'identité que FranceConnect+ a attestée") do
  expect(demand_claims).to include('iss' => Demo::Entrance::CONSOLE.requester_id,
    'familyName' => FranceConnectStubs::DANISH_USERINFO.fetch('family_name'),
    'givenName' => FranceConnectStubs::DANISH_USERINFO.fetch('given_name'),
    'dateOfBirth' => FranceConnectStubs::DANISH_USERINFO.fetch('birthdate'))
end

# A withdrawal not by the requester's server is one under a token narrowed to
# an exchange, and the route admits only the exchange the token names.
Alors("la France reçoit la demande du document sous le jeton que la démarche de démonstration génère pour l'échange ouvert") do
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
  expect(Dir.children(@downloads)).to eq(['Dummy PDF - FI.pdf'])
end

Alors('le fichier enregistré contient le document que la France garde') do
  expect(File.binread(File.join(@downloads, Dir.children(@downloads).sole))).to eq(@held_document.content)
end

# Chapter 4.4 §3.3.2, the Unavailable Response: the contract publishes the
# exchange `deferred`, with the date the provider gave, or none.
Quand('le fournisseur répond par une réponse différée au {string}') do |date|
  announce(responseAvailableAt: date)
end

Quand('le fournisseur répond par une réponse différée sans date') do
  announce
end

# The screen's deadline counts from the click, which the card's own record of
# the request keeps.
Étantdonné('la carte demandée il y a plus de deux minutes') do
  Card::Request.find_by!(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE)
    .update!(created_at: (CardOutcomeWording::GIVE_UP_AFTER + 1.minute).ago)
end

Alors("la carte n'a ni le contour du justificatif arrivé ni celui de l'exigence insatisfaisable") do
  within_card do
    expect(page).to have_css("#{CARD}:not(.requirement-card--unsatisfiable)")
    expect(page).to have_no_css("#{CARD} [data-card-request-block][data-state='delivered']", visible: :all)
  end
end

Alors('le contrat a reçu une seule demande') do
  expect(every_demand.size).to eq(1)
end

Alors('la carte offre de nouveau la liste des pays') do
  within_card { expect(find(CARD)).to have_field(country_label) }
end

Alors('le contrat a reçu deux demandes, chacune sous son propre échange') do
  wait_until_registered(2)

  expect(every_demand.size).to eq(2)
  expect(Demo::Request.distinct.count(:exchange_id)).to eq(2)
end

# The contract then opens another exchange for whatever is asked next, so that
# asking again is told apart from reading the first exchange twice.
def announce(**date)
  stub_exchange_state(status: 'deferred', **date)
  stub_evidence_request(body: { exchange: SECOND_EXCHANGE, conversation: DemoContractStubs::ACCEPTED_CONVERSATION,
                                status: 'pending' }.to_json)
  stub_exchange_state(SECOND_EXCHANGE, status: 'pending')
end

def zone_requests = intercepted_requests(pattern: ZONE_ADDRESS)

def country_requests = intercepted_requests(pattern: COUNTRY_ADDRESS)

def identify_in_line_1_2
  visit admin_demo_root_path
  click_link 'OOTS 1.2'
  find("a[href='#{admin_demo_home_path(version: 'v1.2', procedure: 'T1')}']").click
  sign_in_with('fake')

  expect(page).to have_current_path(admin_demo_documents_path(version: 'v1.2', procedure: 'T1'))
  await_cards
  mark_the_page
end

def combination_requests = intercepted_requests(pattern: EVIDENCE_TYPE_LIST_ADDRESS)

def country_label = I18n.t('components.card_requirement_card.country_label')

# The list as a browser offers it, and its group in the state the DSFR draws:
# `find_field` waits, the lists following the zone, whose answer arrives after
# the step has begun.
def expect_list(label, disabled:)
  group = find_field(label, disabled:).ancestor('.fr-select-group')

  expect(group[:class].split.include?('fr-select-group--disabled')).to eq(disabled)
end

def combination_label = I18n.t('components.card_requirement_card.combination_label')

def combination_prompt = I18n.t('components.card_requirement_card.combination_prompt')

def austrian_type_id(uuid) = "https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/AT/#{uuid}"

# The frame of the card a step names, by its rank among those the page renders.
def rank_of(rank) = REQUIREMENTS.keys.index(rank)

def press_label = I18n.t('components.card_request_zone.submit')

# The sentence alone, the wording carrying a link the translation places.
def disconnected_sentence
  Nokogiri::HTML5.fragment(
    I18n.t('components.card_request_zone.disconnected_html', reload: I18n.t('components.card_request_zone.reload')),
  ).text
end

def mark_the_waiting
  within_card { page.execute_script("document.querySelector('#{BODY}').dataset.scenarioMark = '#{MARK}'") }
end

# The page asked for again, its cards waited for, and the two marks posed
# again.
def reload_the_page
  await_registered_exchanges
  page.refresh
  await_cards
  mark_the_page
end

# Both marks are posed together, the page and, in each card, the element the
# answers splice into: a reload loses the first, and a replacement of the
# element the second.
def mark_the_page
  page.execute_script("window.pageMark = '#{PAGE_MARK}'")
  card_frames.each do |frame|
    within_frame(frame) { mark_the_zone }
  end
end

def mark_the_zone
  page.execute_script("const zone = document.querySelector('#{ZONE}'); if (zone) zone.dataset.scenarioZone = '#{ZONE_MARK}'")
end

# The procedure holds a request the first time its card reads the exchange back,
# an interval after the click is answered. Counted, because a scenario clicking
# two cards has to know both submissions arrived and not just the first.
def wait_until_registered(count = 1)
  wait_until(-> { "#{Demo::Request.count} demande(s) enregistrée(s) sur #{count} : une soumission n'a pas abouti." },
    seconds: INTERVAL * 3) { Demo::Request.count >= count }
end

# The procedure learns an exchange its card opened the first time the card
# reads it, an interval after the click: a page asked for again before then
# resumes its cards without it, as it would for a user that quick.
def await_registered_exchanges
  wait_until(-> { "Échanges ouverts que le registre ne connaît pas : #{unregistered_exchanges}." },
    seconds: INTERVAL * 3) { unregistered_exchanges.empty? }
end

def unregistered_exchanges = sealed_references.keys - Demo::Request.pluck(:exchange_id)

# The requests the double has treated, waited for by count: each is an interval
# after the one before, and Capybara's own waiting governs elements only.
def wait_until_seen(count)
  wait_until(-> { "La zone n'a fait que #{zone_requests.seen.size} requête(s) sur #{count} attendue(s)." },
    seconds: INTERVAL * (count + 2)) { zone_requests.seen.size >= count }
end

# A choice in a list of the card is sent in the background, so the step that
# made it returns before the card has the answer: a reload that follows would
# read the card as it stood. Called inside the card's frame.
def awaiting_the_card_answer(field)
  page.execute_script(<<~JS, field)
    const card = arguments[0].closest('[data-controller~="card-card"]')
    const mark = document.createElement('template')
    mark.className = 'scenario-pending'
    card.querySelector('[data-card-card-target~="foot"]').append(mark)
    window.scenarioCard = card
  JS
  yield field
  wait_until("La carte n'a pas traité la réponse au choix fait dans sa liste.") { card_answered? }
end

# Answered once the card has reloaded, or once it no longer shows its waiting
# and either the answer was spliced into the foot, which takes the mark with it,
# or a failure was announced. Asked while the card reloads, the question finds no
# context to run in.
def card_answered?
  page.evaluate_script(<<~JS)
    (() => {
      const card = window.scenarioCard
      if (!card) return true
      if (card.querySelector('[data-card-card-waiting]')) return false

      return card.querySelector('[data-card-card-target~="status"]').textContent !== '' ||
        !card.querySelector('[data-card-card-target~="foot"] > template.scenario-pending')
    })()
  JS
rescue Ferrum::NoExecutionContextError, Ferrum::ExecutionContextDestroyedError, Ferrum::NodeNotFoundError
  false
end

# What Capybara does for an element, for everything else this suite waits on: a
# browser and a server work in their own threads, and what they have done is
# true a moment after the step that caused it.
def wait_until(complaint, seconds: Capybara.default_max_wait_time)
  limit = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds

  until yield
    raise(complaint.respond_to?(:call) ? complaint.call : complaint) if
      Process.clock_gettime(Process::CLOCK_MONOTONIC) > limit

    sleep 0.05
  end
end

# The address a card posts the answers to the questions of the Data Service
# Directory to, in either line.
ANSWER_ADDRESS = '*/card/v1/provider_classification*'.freeze

# The Greek evidence type the Data Service Directory asks a question about on
# the acceptance environment, the question it asks, the list its
# `sdg:ValueExpression` addresses and the `schemeID` of its `sdg:Identifier` —
# `dsd_classification_required_el_8b3b6a31`.
GREEK_TYPE = 'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/EL/8b3b6a31-9b62-48d7-8926-997df4f91bb5'.freeze
GREEK_CODE_LIST =
  'https://query.cs.acc.oots.tech.ec.europa.eu/codelists/EL/ProjectathonTestCases/8b3b6a31-9b62-48d7-8926-997df4f91bb5'.freeze
GREEK_SCHEME = 'https://sr.acc.oots.tech.ec.europa.eu/codelists/EL/ProjectathonTestCases'.freeze

# Each question by the words the card asks it in: the first is the one the
# capture carries, the two others are written beside it to make the three types
# chapter 3.1.4 §4.4.3.3 has a requester support.
QUESTIONS = {
  'Projectathon test case' => '1254f10f-406e-4f28-b1ba-d107b93fa264',
  'Were you born abroad?' => '6e0c0b8a-8c1c-4a8f-9b0e-2f1f6d0f1a01',
  'Your passport number' => '6e0c0b8a-8c1c-4a8f-9b0e-2f1f6d0f1a02',
}.freeze

# The control each form of question is asked in, as the scenario names it.
QUESTION_FORMS = { 'liste' => 'select', '"Oui" ou "No"' => 'radio', 'champ texte' => 'text' }.freeze

# The slot that carries the questions of the capture, and the one element it
# holds.
REQUESTED_CONCEPTS = %r{<rim:Slot name="UserRequestedClassificationConcepts">.*?</rim:Slot>}m
QUESTION_ELEMENT = %r{<rim:Element xsi:type="rim:AnyValueType">.*?</rim:Element>}m

# Greece named in the code list as the scenarios name it, its two evidence types
# published for the requirement of the card, the question of its Data Service
# Directory on the first, the list of values the question addresses, and the
# answer to `TC03` naming `AP_EL_02`. Doubled after the `Contexte`, so that
# WebMock prefers these, and the page asked for again so that its list of
# countries carries the name.
Étantdonné('la Grèce posant une question sur le fournisseur de {string}') do |_title|
  stub_greece
  stub_dsd_for_greece(common_services_answer('dsd_classification_required_el_8b3b6a31'))
  stub_greek_answer({ QUESTIONS.fetch('Projectathon test case') => 'TC03' }, 'dsd_data_services_el_8b3b6a31_tc03')
  reload_the_page
end

# The capture's question, then a `boolean` and a `string` written after it in
# the same slot: the acceptance environment asks no such thing, so the answer is
# fabricated beside the capture and its signature doubled.
Étantdonné('la Grèce posant une question de chaque type sur le fournisseur de {string}') do |_title|
  stub_directory_signature
  stub_greece
  body = common_services_answer('dsd_classification_required_el_8b3b6a31').first.sub(QUESTION_ELEMENT) do |codelist|
    codelist + fabricated_question('boolean', 'Were you born abroad?') + fabricated_question('string', 'Your passport number')
  end
  stub_dsd_for_greece([body, { 'content-type' => 'application/x-ebrs+xml' }])
  stub_greek_answer(
    { QUESTIONS.fetch('Projectathon test case') => 'TC03', QUESTIONS.fetch('Were you born abroad?') => 'true',
      QUESTIONS.fetch('Your passport number') => 'AB123456' }, 'dsd_data_services_el_8b3b6a31_tc03'
  )
  reload_the_page
end

# `R-DSD-ERR-S022` makes the slot mandatory in a `DSD:ERR:0005`; a directory
# leaving it out asks nothing anybody could answer.
Quand('la Grèce ne pose plus que sa question sans classification') do
  stub_directory_signature
  body = common_services_answer('dsd_classification_required_el_8b3b6a31').first.sub(REQUESTED_CONCEPTS, '')
  stub_dsd_for_greece([body, { 'content-type' => 'application/x-ebrs+xml' }])
end

Étantdonné('la liste des valeurs de la question injoignable, au Data Service Directory comme au Semantic Repository') do
  stub_request(:get, GREEK_CODE_LIST).to_return(status: 503)
  stub_request(:get, "#{GREEK_SCHEME}?redirect=yes").to_return(status: 503)
end

# `DSD:ERR:0001` is the refusal captured for France, whose signature covers the
# body alone; `DSD:ERR:0006`, which the acceptance environment does not produce,
# is that same capture under the code the table of chapter 3.1.4 §4.4.2 gives
# it, its signature doubled.
Étantdonné('le Data Service Directory refusant la réponse {string} en {string}') do |value, code|
  body, headers = common_services_answer('dsd_no_service_fr')
  unless code == 'DSD:ERR:0001'
    stub_directory_signature
    body = body.sub('DSD:ERR:0001', code)
  end

  stub_greek_answer({ QUESTIONS.fetch('Projectathon test case') => value }, [body, headers])
end

Étantdonné('la réponse aux questions répondue en {string} sans l\'en-tête "Deferred-Fragment", puis coupée, devant le navigateur') do |status|
  answer_requests.answer(status: status.to_i, body: BAD_GATEWAY_PAGE).cut
end

# Whatever the control: the value a list offers, the label of a radio button,
# the words typed in a field.
Quand("l'usager répond {string} à la question {string}") do |value, question|
  within_card do
    group = question_group(question)

    case question_control(group)
    when 'select' then group.find('select').find('option', exact_text: value).select_option
    when 'radio' then group.find('label', exact_text: value).click
    else group.find('input').tap { |field| field.set(value) }.send_keys(:enter)
    end
  end
end

Alors('la carte pose la question {string} dans une liste ouverte sur {string}') do |question, prompt|
  within_card do
    expect(question_control(question_group(question))).to eq('select')
    expect(question_group(question).find('select')).to have_css('option:checked', exact_text: prompt)
  end
end

Alors('la carte pose la question {string} dans un champ texte') do |question|
  within_card { expect(question_control(question_group(question))).to eq('text') }
end

Alors("la carte pose, dans l'ordre, les questions :") do |table|
  asked = within_card do
    all("#{CARD} [data-card-card-question]").map do |group|
      [group.first('label, legend').text.sub(directory_value_meaning, '').squish, question_control(group)]
    end
  end

  expect(asked).to eq(table.hashes.map { |row| [row['question'], QUESTION_FORMS.fetch(row['forme'])] })
end

Alors('la question {string} offre {string}') do |question, value|
  within_card { expect(question_group(question).find('select')).to have_css('option', exact_text: value) }
end

Alors("la question {string} n'offre plus {string}") do |question, value|
  within_card { expect(question_group(question).find('select')).to have_no_css('option', exact_text: value) }
end

Alors('la question {string} affiche {string}') do |question, value|
  within_card do
    group = question_group(question)

    if question_control(group) == 'select'
      expect(group.find('select')).to have_css('option:checked', exact_text: value)
    else
      expect(group).to have_field(with: value)
    end
  end
end

# Each answer leaves as it is given, as a country or a type chosen does.
Alors("la carte n'offre pas de bouton pour répondre") do
  within_card { expect(find(CARD)).to have_no_css('form.requirement-card__questions button') }
end

Alors("la carte n'offre aucune question") do
  within_card { expect(find(CARD)).to have_no_css('[data-card-card-question]') }
end

Alors('la carte affiche sous ses questions {string}') do |sentence|
  within_card do
    expect(page).to have_css("#{CARD} [data-card-card-target='answerFailure']", text: sentence, normalize_ws: true)
  end
end

Alors("le Data Service Directory n'a reçu aucune réponse") do
  expect(directory_queries.select { |query| QUESTIONS.values.any? { |id| query.key?(id) } }).to be_empty
end

# Chapter 3.1.4 §4.4.3.3: the same query, a parameter per question named by
# its identifier.
Alors('le Data Service Directory a reçu la réponse {string} à la question {string}') do |value, question|
  expect(answered_query(QUESTIONS.fetch(question) => value)).to have_been_made.at_least_once
end

Alors('le contrat a reçu la demande avec la réponse {string} à la question {string}') do |value, question|
  wait_until("Le contrat n'a reçu aucune demande portant la réponse #{value}.") do
    contract_demands.any? do |demand|
      demand_body(demand).dig('providerClassification', QUESTIONS.fetch(question)) == value
    end
  end
end

def answer_requests = intercepted_requests(pattern: ANSWER_ADDRESS)

# The queries the Data Service Directory received, each read as the route reads
# it, counted the way `contract_demands` counts the demands of the contract.
def directory_queries
  WebMock::RequestRegistry.instance.requested_signatures.hash.flat_map do |signature, times|
    next [] unless signature.uri.path == '/dsd/rest/search'

    [Rack::Utils.parse_query(signature.uri.query.to_s)] * times
  end
end

def stub_greece
  stub_code_list(countries: CodeListStubs::DEFAULT_COUNTRIES.merge('EL' => 'Grèce (la)'),
    country_names: CodeListStubs::DEFAULT_COUNTRY_NAMES.merge('EL' => 'Greece'))
  stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_el', country: 'EL')
  stub_greek_code_list
end

def stub_greek_code_list
  resolve_greek_lists
  stub_request(:get, GREEK_CODE_LIST)
    .to_return(body: Rails.root.join('spec/fixtures/common_services/classification_list_el_projectathon.gc').read,
      headers: { 'Content-Type' => 'text/plain;charset=UTF-8' })
end

# Resolved to a public address, so that no scenario depends on a real DNS.
def resolve_greek_lists
  allow(PublicHost).to receive(:addresses).and_call_original
  { GREEK_CODE_LIST => '93.184.216.34', GREEK_SCHEME => '93.184.216.35' }.each do |list, address|
    allow(PublicHost).to receive(:addresses).with(URI(list).host).and_return([address])
  end
end

def stub_dsd_for_greece((body, headers))
  stub_directory_body('dsd', 'dataservices-by-evidencetype', body, headers, evidence_type: GREEK_TYPE)
end

# Declared after the question, so that WebMock, which takes the last stub
# matching, serves it to the query carrying these answers alone.
def stub_greek_answer(answers, answer)
  body, headers = answer.is_a?(String) ? common_services_answer(answer) : answer

  stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search")
    .with(query: hash_including('evidence-type-classification' => GREEK_TYPE, **answers))
    .to_return(body:, headers:)
end

def answered_query(answers)
  a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search")
    .with(query: hash_including('evidence-type-classification' => GREEK_TYPE, 'country-code' => 'EL', **answers))
end

def fabricated_question(type, question)
  <<~XML
    <rim:Element xsi:type="rim:AnyValueType">
        <sdg:EvidenceProviderClassification>
            <sdg:Identifier>#{QUESTIONS.fetch(question)}</sdg:Identifier>
            <sdg:Type>#{type}</sdg:Type>
            <sdg:Description lang="EN">#{question}</sdg:Description>
        </sdg:EvidenceProviderClassification>
    </rim:Element>
  XML
end

# The group of one question, found by the words it is asked in.
def question_group(question)
  find("#{CARD} [data-card-card-question]", text: question)
end

def question_control(group)
  return 'select' if group.has_css?('select', wait: false)
  return 'radio' if group.has_css?('input[type=radio]', visible: :all, wait: false)

  'text'
end

def directory_value_meaning = I18n.t('components.directory_value.meaning')

Quand("l'usager ouvre la section d'ajout d'une carte") do
  open_addition
end

Quand("l'usager cherche l'exigence {string}") do |terms|
  search_requirement(terms)
end

Quand("l'usager vide la recherche d'une exigence") do
  find_field(I18n.t('admin.demo.documents.show.add.search')).send_keys([:control, 'a'], :backspace)
end

# The DSFR hides what a folded section holds: neither the field nor the list is
# there to be read.
Alors('la liste des exigences à ajouter est en ordre alphabétique') do
  names = all('#exigences-a-ajouter > li .entry__name', visible: :all).map { |name| name.text(:all) }

  expect(names).to eq(names.sort_by(&:downcase))
end

Alors("le champ de recherche d'une exigence a le focus") do
  expect(page.evaluate_script('document.activeElement.id')).to eq('recherche-exigence')
end

Alors("la section d'ajout d'une carte est ouverte") do
  expect(page).to have_css("h2 button[aria-controls='ajout-exigence'][aria-expanded='true']",
    text: I18n.t('admin.demo.documents.show.add.heading'))
  expect(page).to have_field(I18n.t('admin.demo.documents.show.add.search'))
end

Alors("la section d'ajout d'une carte est repliée") do
  expect(page).to have_css("h2 button[aria-controls='ajout-exigence'][aria-expanded='false']",
    text: I18n.t('admin.demo.documents.show.add.heading'))
  expect(page).to have_no_field(I18n.t('admin.demo.documents.show.add.search'))
  expect(page).to have_no_css('#exigences-a-ajouter')
end

Alors('la liste des exigences à ajouter ne montre que {string}') do |name|
  expect(page).to have_css('#exigences-a-ajouter > li', count: 1)
  expect(requirements_to_add).to eq([name])
end

Alors('la liste des exigences à ajouter ne montre que {string} et {string}') do |first, second|
  expect(page).to have_css('#exigences-a-ajouter > li', count: 2)
  expect(requirements_to_add).to eq([first, second])
end

Alors('la liste des exigences à ajouter est vide') do
  expect(page).to have_no_css('#exigences-a-ajouter > li')
end
