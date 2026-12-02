# The requirements of the acceptance catalogue these scenarios start from, by
# the English name the captured answer gives them.
DECLARATION_REQUIREMENTS = {
  'Proof of birth' => 'df81cba1-1936-46fe-ad4b-53254b79bf55',
  'Proof of nationality' => 'b1077fa7-e9d5-4c67-8957-b2b56fcc8f32',
  'Proof of disability' => 'f96edff2-ed1e-46a0-bc81-1d04014e34ae',
}.freeze

def open_declared_requirement(name)
  visit admin_french_declaration_requirement_path(DECLARATION_REQUIREMENTS.fetch(name))
end

Étantdonné("la déclaration française de l'exemple") do
  Oots::DeclarationSpecimen.new.declaration.persist!
end

Quand("l'administrateur ouvre l'exigence {string} de la déclaration") do |name|
  open_declared_requirement(name)
end

Quand("il ouvre le formulaire d'un nouveau justificatif") do
  click_on 'Un nouveau justificatif y répond seul'
end

Quand('il recherche {string} parmi les exigences') do |terms|
  fill_in 'Rechercher une exigence', with: terms
end

Alors("le formulaire n'offre que l'exigence {string}") do |name|
  within('#nouveau-justificatif-exigences') do
    expect(page).to have_css('.fr-checkbox-group', visible: :visible, count: 1)
    expect(page).to have_css('.fr-checkbox-group', text: name, visible: :visible)
  end
end

Quand("l'administrateur déclare sur l'exigence {string} un nouveau justificatif {string} au format PDF") do |requirement, name|
  open_declared_requirement(requirement)
  click_on 'Un nouveau justificatif y répond seul'
  within('#nouveau-justificatif') do
    fill_in 'Nom (anglais) *', with: name
    check 'PDF', allow_label_click: true
    choose 'Substantiel', allow_label_click: true
    click_on 'Enregistrer'
  end
end

Quand("il déclare sur l'exigence {string} que le justificatif {string} y répond") do |requirement, name|
  open_declared_requirement(requirement)
  select name, from: 'Un justificatif déjà déclaré y répond seul'
  click_on 'Ajouter'
end

Quand("il déclare sur l'exigence {string} qu'aucun justificatif français n'y répond") do |requirement|
  open_declared_requirement(requirement)
  click_on "Déclarer qu'aucun justificatif français n'y répond"
end

Alors("la page de l'exigence {string} affiche {string}") do |requirement, text|
  expect(page).to have_current_path(admin_french_declaration_requirement_path(DECLARATION_REQUIREMENTS.fetch(requirement)))
  expect(page).to have_text(text)
end
