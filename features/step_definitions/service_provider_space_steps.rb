# Written in the base, as the team registers a service provider in a console on
# the server.
Étantdonné(
  'un fournisseur de service inscrit pour les démarches {string} et {string}, qui nomme l\'utilisateur ProConnect nommé de démonstration',
) do |first, second|
  stub_code_list
  agent = ProviderAgent.demonstration
  @registration = RequesterRegistration.register!(
    siret: agent.siret, name: 'Fournisseur de service de démonstration', agent_emails: [agent.email],
    jwks_url: 'https://demarche-exemple.gouv.fr/auth/public_keys',
    delivery_url: 'https://demarche-exemple.gouv.fr/oots/document', origins: ['https://demarche-exemple.gouv.fr'],
    procedures: { first => nil, second => nil }
  )
end

Quand("l'utilisateur ProConnect nommé de démonstration ouvre l'espace du fournisseur de service") do
  visit provider_space_root_path
  click_button I18n.t('provider_space.connections.sign_in.development.button')
end

Quand('il choisit de modifier son raccordement') do
  click_link I18n.t('provider_space.connections.show.edit')
end

Quand('il ajoute l\'origine {string}') do |origin|
  field = find_field(I18n.t('provider_space.connections.labels.origins'))
  field.set("#{field.value}\n#{origin}")
end

Quand('il dispense la démarche {string} de prévisualisation, sur la base légale {string}') do |code, basis|
  check "exemptions[#{code}][exempted]"
  fill_in "exemptions[#{code}][basis]", with: basis
end

Quand('il envoie le formulaire') do
  click_button I18n.t('provider_space.connections.edit.submit')
end

Quand("l'équipe retire son adresse de l'inscription") do
  @registration.reload.update!(agent_emails: [])
end

Quand("il ouvre de nouveau l'espace du fournisseur de service") do
  visit provider_space_root_path
end

# What the requester contract reads of the registration at each request.
Alors('la demande suivante du portail est dispensée de prévisualisation pour la démarche {string} seule') do |code|
  expect(RequesterRegistration.find_by!(siret: @registration.siret).to_evidence_requester.preview_exemptions)
    .to eq([code])
end

Alors("l'espace du fournisseur de service affiche l'origine {string}, sans aucun champ") do |origin|
  expect(page).to have_text(origin)
  expect(page).to have_no_css('main input, main textarea')
end

Alors("l'inscription du fournisseur de service contient l'origine {string}") do |origin|
  expect(@registration.reload.origins).to include(origin)
end
