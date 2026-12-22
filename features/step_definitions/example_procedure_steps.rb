# The example procedures of the public demonstration (OOTS-408, OOTS-409), in a browser:
# the identification is the whole European flow, doubled as the demonstration
# procedure's scenarios double it, and the card is placed by the real loader.
EXAMPLE_EXCHANGE = 'aaaaaaaa-0000-4000-8000-000000000408'.freeze

Quand("un visiteur ouvre la démarche d'exemple") do
  visit example_portal.root
end

Quand('un visiteur ouvre le portail belge simulé') do
  @example_portal = BELGIAN_PORTAL
  visit example_portal.root
end

Alors("l'accueil de la démarche d'exemple s'affiche") do
  expect(page).to have_current_path(example_portal.root)
  expect(page).to have_css('main h1', text: example_portal.title)
end

Alors("l'accueil du portail belge simulé s'affiche") do
  step("l'accueil de la démarche d'exemple s'affiche")
end

Étantdonné("un visiteur identifié sur la démarche d'exemple") do
  identify_on_example_portal
end

Étantdonné('un visiteur identifié sur le portail belge simulé') do
  @example_portal = BELGIAN_PORTAL
  identify_on_example_portal
end

def identify_on_example_portal
  stub_example_portal_surroundings
  visit example_portal.root
  sign_in_with('fake')
  expect(page).to have_current_path(example_portal.form_path)
end

def stub_example_portal_surroundings
  browse_demo_under_localhost
  stub_browser_france_connect
  serve_demo_under_localhost
  stub_code_list
  stub_directory_resolution
  stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_fr')
  stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fi')
  stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fi')
  stub_oots_france_public_keys
end

Alors("le formulaire de la démarche d'exemple s'affiche") do
  expect(page).to have_css('main h1', text: example_portal.title)
  expect(page).to have_css('.identity-card', text: 'Sørensen')
end

Alors('le formulaire du portail belge simulé s\'affiche') do
  step("le formulaire de la démarche d'exemple s'affiche")
end

Quand('le visiteur choisit {string}') do |label|
  choose(label, allow_label_click: true)
end

Alors('le formulaire affiche le champ du diplôme et aucune carte de demande') do
  expect(page).to have_field('diploma_file', type: 'file', visible: :all, disabled: false)
  expect(page).to have_no_css('oots-request-card', visible: :all)
end

Alors('le formulaire pose la carte de demande, sans le champ du diplôme') do
  expect(page).to have_css('[data-example-application-target="slot"] oots-request-card[procedure="AM1"]', visible: :all)
  expect(page).to have_no_field('diploma_file', type: 'file', visible: :visible)
end

Quand('le visiteur remplit sa profession et son adresse') do
  select example_portal.profession_label, from: example_portal.field(:profession)
  fill_in example_portal.field(:street), with: example_portal.street
  fill_in example_portal.field(:postal_code), with: example_portal.postal_code
  fill_in example_portal.field(:city), with: example_portal.city
end

Quand('le visiteur joint le fichier {string} comme diplôme') do |diploma|
  path = File.join(Dir.mktmpdir, diploma)
  File.write(path, '%PDF-1.4')
  attach_file 'diploma_file', path, make_visible: true
end

Quand('le visiteur dépose le dossier') do
  click_button I18n.t('demonstration.example.applications.show.submit')
end

Alors('la page du dossier déposé affiche {string}') do |diploma|
  expect(page).to have_current_path(example_portal.submitted_path)
  expect(page).to have_css('dl.example-summary', text: diploma)
end

# The address the loader brings the visitor back to: the form's, with
# `oots_exchange`. The page is loaded anew, as it is after the preview space.
Quand("le visiteur revient de l'espace de prévisualisation sur le formulaire") do
  stub_exchange_state(EXAMPLE_EXCHANGE, status: 'pending')
  visit "#{example_portal.form_path}?oots_exchange=#{EXAMPLE_EXCHANGE}"
end

Alors('le formulaire a toujours sa profession et son adresse') do
  expect(page).to have_select(example_portal.field(:profession), selected: example_portal.profession_label)
  expect(page).to have_field(example_portal.field(:street), with: example_portal.street)
  expect(page).to have_field(example_portal.field(:city), with: example_portal.city)
end

# OOTS-409 RG16: read off the tab's storage, where the form keeps what was
# typed for the way back from the preview space.
Alors("l'onglet garde la saisie pour ce portail seul") do
  kept = ->(portal) { page.evaluate_script("sessionStorage.getItem('oots-#{portal.entrance.name}-application')") }
  others = [DELIVERED_PORTAL, BELGIAN_PORTAL] - [example_portal]

  expect(JSON.parse(kept.call(example_portal))).to include("#{example_portal.form_class.model_name.param_key}[city]" => example_portal.city)
  expect(others.map { kept.call(it) }).to eq([nil] * others.size)
end

# Back from the preview space, the card is at the top of the window, or as
# near it as the end of the page lets the window scroll.
Alors('la page s\'ouvre sur la carte de demande') do
  top, scrolled_to_end = page.evaluate_script(<<~JS)
    [document.querySelector('[data-example-application-target="slot"]').getBoundingClientRect().top,
     window.scrollY + window.innerHeight >= document.documentElement.scrollHeight - 1]
  JS
  expect(top).to be_between(0, 50).or(be_between(0, page.evaluate_script('window.innerHeight')).and(satisfy { scrolled_to_end }))
end

Alors('la page s\'ouvre en haut du formulaire') do
  expect(page.evaluate_script('window.scrollY')).to eq(0)
end

Alors('la récupération par OOTS est choisie') do
  expect(page).to have_checked_field(example_portal.field(:diploma_source_retrieve), visible: :all)
  expect(page).to have_css("oots-request-card[exchange='#{EXAMPLE_EXCHANGE}']", visible: :all)
end

Alors("le formulaire dit que le diplôme n'a pas encore été récupéré") do
  message = I18n.t('activemodel.errors.models.example_application_form.attributes.diploma_source.not_retrieved')
  expect(page).to have_css('#diplome-messages', text: message)
end
