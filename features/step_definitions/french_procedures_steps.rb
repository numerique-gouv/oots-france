# The exigences the form of a procedure offers, one checkbox each.
def offered_requirements = all('#exigences-de-la-demarche > *', visible: :visible)

Quand("l'administrateur ouvre la déclaration française") do
  visit admin_declaration_root_path
end

Quand('il suit la tuile {string}') do |title|
  find('.fr-tile a', text: title).click
end

Alors('il voit la liste des démarches françaises') do
  expect(page).to have_css('h1', text: 'Démarches françaises')
  expect(page).to have_current_path(admin_declaration_procedures_path)
end

Quand("l'administrateur ouvre la liste des démarches françaises") do
  visit admin_declaration_procedures_path
end

Alors('seule la démarche {string} reste affichée, et le décompte le dit') do |code|
  expect(page).to have_css('#demarches-francaises > *', count: 1)
  expect(find('#demarches-francaises .fr-card__title').text).to start_with(code)
  expect(page).to have_css('#decompte-demarches-francaises', exact_text: 'Une démarche')
end

Quand("l'administrateur ouvre le formulaire d'une démarche française") do
  visit new_admin_declaration_procedure_path
end

# The procedure `00` of the catalogue the Evidence Broker publishes: its form
# is valid as it opens, and sent it would open a publication.
Quand("l'administrateur ouvre le formulaire de la démarche d'essai déjà publiée") do
  visit edit_admin_declaration_procedure_path('92c27c13-5c49-439b-a334-683d736a0cb7')
end

Quand("il coche l'exigence {string}") do |name|
  find('#exigences-de-la-demarche label', exact_text: name).click
end

Alors('seules les exigences {string} et {string} restent affichées') do |first, second|
  expect(page).to have_css('#exigences-de-la-demarche > *', count: 2)
  expect(offered_requirements.map(&:text)).to contain_exactly(first, second)
end

Quand('il appuie sur Entrée') do
  filter_field.send_keys(:enter)
end

Alors("le formulaire n'est pas envoyé") do
  expect(page).to have_current_path(edit_admin_declaration_procedure_path('92c27c13-5c49-439b-a334-683d736a0cb7'))
  expect(filter_field.value).to eq('enrolment')
  expect(LcmSubmission.count).to eq(0)
end
