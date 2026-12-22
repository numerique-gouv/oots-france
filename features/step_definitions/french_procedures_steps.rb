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

Quand('il clique sur {string}') do |label|
  click_on label
end

Quand('il choisit le code {string}') do |code|
  code_field.click
  find("#procedure_procedure_code-list [role='option'][data-value='#{code}']").click
  @added_code = code
end

# Lines of `Procedures-CodeList.gc` 2.0.1 as the Commission publishes them,
# line breaks of the French column included.
PUBLISHED_PROCEDURES = {
  'R1' => ['Requesting proof of registration of birth', "Demander une attestation d’enregistrement d’une \nnaissance"],
  'T1' => [CodeListStubs::STUDY_FINANCING_NAME,
           "Demander à un organisme public ou une institution \npublique le financement d’études supérieures, par \n" \
           'exemple par des bourses et des prêts'],
  'AM1' => ['Recognition of professional qualifications, including vocational education and training',
            'Reconnaissance de qualifications professionnelles, y compris l’enseignement et la formation professionnels'],
  'V1' => ['Registering a change of address', 'Faire enregistrer un changement d’adresse'],
  'V5' => ['Acquiring and renewing a driving licence', 'Obtenir ou renouveler un permis de conduire'],
  'X9' => ['Registration as a repair service, seller of refurbished goods or purchaser of refurbished goods',
           'Enregistrement en tant que service de réparation ou de remise à neuf'],
  'X10' => ['Notification of a data intermediation services provider',
            'Notification d’un prestataire de services d’intermédiation de données'],
}.freeze

TITLE_LANGUAGES = { 'anglais' => 'en', 'français' => 'fr' }.freeze

def code_field = find_by_id('procedure_procedure_code')

def title_field(lang) = find("#procedure_title_#{lang}")

def title_in(language) = title_field(TITLE_LANGUAGES.fetch(language))

def filled_hint(lang) = title_field(lang).find(:xpath, '..').find('[data-filled-hint]', visible: :all)

Étantdonné('la liste des démarches publiée avec les TDD') do
  stub_code_list(procedures: PUBLISHED_PROCEDURES.transform_values(&:last),
    procedure_names: PUBLISHED_PROCEDURES.transform_values(&:first))
end

Quand('il tape {string} dans le code de la démarche') do |text|
  code_field.click
  code_field.send_keys([:control, 'a'], :backspace, text)
end

Alors('seul le code {string} est proposé') do |code|
  expect(page).to have_css('#procedure_procedure_code-list [role="option"]', count: 1)
  expect(find('#procedure_procedure_code-list [role="option"]')['data-value']).to eq(code)
end

Alors('aucun code n\'est proposé, et la liste affiche {string}') do |text|
  expect(page).to have_no_css('#procedure_procedure_code-list [role="option"]')
  expect(page).to have_css('.combobox__empty', exact_text: text)
end

Quand('il appuie sur Entrée dans le code de la démarche') do
  code_field.send_keys(:enter)
end

Alors('le code de la démarche affiche {string}') do |text|
  expect(code_field.value).to eq(text)
end

Alors("le formulaire de la démarche d'essai n'est pas envoyé") do
  expect(page).to have_current_path(edit_admin_declaration_procedure_path('92c27c13-5c49-439b-a334-683d736a0cb7'))
  expect(LcmSubmission.count).to eq(0)
end

Alors("l'intitulé {word} affiche {string}, repris pour {string}") do |language, title, code|
  lang = TITLE_LANGUAGES.fetch(language)
  expect(title_field(lang).value).to eq(title)
  expect(filled_hint(lang)).to have_text("Repris de la liste des démarches pour #{code} ; vous pouvez le changer.")
end

Alors("l'intitulé {word} affiche {string}") do |language, title|
  expect(title_in(language).value).to eq(title)
end

Alors("l'intitulé {word} n'affiche plus d'indice") do |language|
  expect(filled_hint(TITLE_LANGUAGES.fetch(language))).not_to be_visible
end

Alors("l'intitulé {word} est vide") do |language|
  expect(title_in(language).value).to eq('')
end

Quand('il vide le code de la démarche') do
  code_field.send_keys([:control, 'a'], :backspace, :tab)
end

Alors("aucun code de démarche n'est choisi") do
  expect(code_field.value).to eq('')
  expect(page).to have_field('procedure[procedure_code]', type: :hidden, with: '', visible: :hidden)
end

Alors('le décompte des exigences affiche {string}') do |text|
  expect(page).to have_css('#decompte-exigences-demarche', exact_text: text)
end

def requirement_tag(name) = find('.requirements-frame__chosen button', exact_text: name)

Alors("l'étiquette de l'exigence {string} s'affiche sous le filtre") do |name|
  expect(requirement_tag(name)['aria-label']).to eq("Retirer #{name}")
end

Quand("il retire l'étiquette de l'exigence {string}") do |name|
  requirement_tag(name).click
end

Alors("l'exigence {string} n'est plus cochée, et son étiquette ne s'affiche plus") do |name|
  expect(page).to have_no_css('.requirements-frame__chosen button', exact_text: name)
  box_id = find('#exigences-de-la-demarche label', exact_text: name)['for']
  expect(find("##{box_id}", visible: :all)).not_to be_checked
end

Quand("il saisit l'intitulé anglais {string}") do |title|
  fill_in 'procedure[title_en]', with: title
  @added_title = title
end

Quand('il enregistre la démarche') do
  click_button I18n.t('admin.declaration.procedures.form.save')
end

Alors("il voit la page de la publication, qui affiche son message d'attente et un lien vers la liste des démarches") do
  expect(page).to have_css('h1', text: I18n.t('admin.declaration.submissions.show.title'))
  expect(page).to have_css('[role="status"]', text: I18n.t('admin.declaration.submissions.show.preparing'))
  expect(page).to have_link(I18n.t('admin.declaration.submissions.show.back_to_procedures'), href: admin_declaration_procedures_path)
end

# The page of the publication reloads on its own every
# `SubmissionsController::REFRESH` seconds, and the reload that follows the
# answer can come a whole period later: the wait covers several.
Alors("l'administrateur voit, sans cliquer, la liste des démarches françaises") do
  using_wait_time(Admin::Declaration::SubmissionsController::REFRESH * 3) do
    expect(page).to have_css('h1', text: I18n.t('admin.declaration.procedures.index.title'))
  end
  expect(page).to have_current_path(admin_declaration_procedures_path(relue: 1))
end

Alors('la liste affiche la démarche {string} intitulée {string}') do |code, title|
  cards = all('#demarches-francaises > *').select { |card| card.find('.fr-card__title').text.start_with?(code) }
  expect(cards.map(&:text)).to include(a_string_including(title))
end

Quand('il ouvre la liste des codes de démarche') do
  code_field.click
  expect(page).to have_css('#procedure_procedure_code-list [role="option"]', minimum: 1)
end

# The declaration of `T1` in the catalogue the Evidence Broker publishes, whose
# English title is the one the list gives `T1`, and which rests on one
# requirement.
Quand("l'administrateur ouvre la modification de la démarche {string} déjà publiée") do |code|
  visit edit_admin_declaration_procedure_path({ 'T1' => '4037fb4d-a38f-4b81-9eb1-063411acc446' }.fetch(code))
end

Quand('il vide le filtre des exigences') do
  filter_field.send_keys([:control, 'a'], :backspace)
end
