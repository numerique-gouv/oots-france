# The example procedure of the public demonstration (OOTS-408), in a browser:
# the identification is the whole European flow, doubled as the demonstration
# procedure's scenarios double it, and the card is placed by the real loader.
EXAMPLE_EXCHANGE = 'aaaaaaaa-0000-4000-8000-000000000408'.freeze

Quand("un visiteur ouvre la démarche d'exemple") do
  visit demonstration_example_root_path
end

Alors("l'accueil de la démarche d'exemple s'affiche") do
  expect(page).to have_current_path(demonstration_example_root_path)
  expect(page).to have_css('main h1', text: I18n.t('demonstration.example.title'))
end

Étantdonné("un visiteur identifié sur la démarche d'exemple") do
  browse_demo_under_localhost
  stub_browser_france_connect
  serve_demo_under_localhost
  stub_code_list
  stub_directory_resolution
  stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_fr')
  stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fi')
  stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fi')
  stub_oots_france_public_keys

  visit demonstration_example_root_path
  sign_in_with('fake')
  expect(page).to have_current_path(demonstration_example_application_path)
end

Alors("le formulaire de la démarche d'exemple s'affiche") do
  expect(page).to have_css('main h1', text: I18n.t('demonstration.example.title'))
  expect(page).to have_css('.identity-card', text: 'Sørensen')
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
  select I18n.t('demonstration.example.professions.nurse'), from: 'example_application_form_profession'
  fill_in 'example_application_form_street', with: '20 avenue de Ségur'
  fill_in 'example_application_form_postal_code', with: '75007'
  fill_in 'example_application_form_city', with: 'Paris'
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
  expect(page).to have_current_path(demonstration_example_submitted_application_path)
  expect(page).to have_css('dl.example-summary', text: diploma)
end

# The address the loader brings the visitor back to: the form's, with
# `oots_exchange`. The page is loaded anew, as it is after the preview space.
Quand("le visiteur revient de l'espace de prévisualisation sur le formulaire") do
  stub_exchange_state(EXAMPLE_EXCHANGE, status: 'pending')
  visit demonstration_example_application_path(oots_exchange: EXAMPLE_EXCHANGE)
end

Alors('le formulaire a toujours sa profession et son adresse') do
  expect(page).to have_select('example_application_form_profession', selected: I18n.t('demonstration.example.professions.nurse'))
  expect(page).to have_field('example_application_form_street', with: '20 avenue de Ségur')
  expect(page).to have_field('example_application_form_city', with: 'Paris')
end

Alors('la récupération par OOTS est choisie') do
  expect(page).to have_checked_field('example_application_form_diploma_source_retrieve', visible: :all)
  expect(page).to have_css("oots-request-card[exchange='#{EXAMPLE_EXCHANGE}']", visible: :all)
end

Alors("le formulaire dit que le diplôme n'a pas encore été récupéré") do
  message = I18n.t('activemodel.errors.models.example_application_form.attributes.diploma_source.not_retrieved')
  expect(page).to have_css('#diplome-messages', text: message)
end
