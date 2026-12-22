Quand("un visiteur ouvre l'accueil du site") do
  visit root_path
end

Alors("l'accueil du site s'affiche") do
  expect(page).to have_current_path(root_path)
  expect(page).to have_css('main h1', text: I18n.t('home.index.hero.title'))
end

Étantdonné('une copie des annuaires de production') do
  stub_code_list
  take_snapshot
end

Quand('un visiteur ouvre la page des justificatifs disponibles') do
  visit available_evidence_index_path
end

Alors('la page des justificatifs disponibles affiche la copie des annuaires') do
  expect(page).to have_css('main h1', text: I18n.t('available_evidence.title'))
  expect(page).to have_css('main a[href^="/justificatifs_disponibles/"]')
end

Quand('un visiteur ouvre la page du raccordement') do
  visit onboarding_path
end

Alors('la page du raccordement s\'affiche') do
  expect(page).to have_current_path(onboarding_path)
  expect(page).to have_css('main h1', text: I18n.t('onboarding.show.hero.title'))
end

Quand('un visiteur ouvre la page des développeurs') do
  visit developers_path
end

Alors('la page des développeurs s\'affiche') do
  expect(page).to have_current_path(developers_path)
  expect(page).to have_css('main h1', text: I18n.t('developers.show.hero.title'))
end

Quand("un visiteur ouvre le guide d'intégration") do
  visit developers_integration_path
end

Alors("le guide d'intégration s'affiche") do
  expect(page).to have_current_path(developers_integration_path)
  expect(page).to have_css('main h1', text: I18n.t('developers.integrations.show.title'))
end

Quand('un visiteur ouvre la version publique de la démarche de démonstration') do
  visit '/demonstration'
end

Alors("l'écran du choix de la version s'affiche") do
  expect(page).to have_current_path('/demonstration')
  expect(page).to have_css('.fr-card__title a[href="/demonstration/v2.0"]')
end

# The type France previews without identifying the user again
# (`ServedEvidenceType.reauthentication_waived?`): the space shows the request
# and the choice to a browser that never identified, which no double of
# FranceConnect+ then has to stand in for. The deployment is stated here, the
# default profile reading no `.env`: the address the space is issued under is
# rooted where the browser finds this application.
Étantdonné('un espace de prévisualisation pour un type que la France montre sans nouvelle identification') do
  allow(Settings).to receive_messages(oots_france_url: page.server.base_url)
  document = Nokogiri::XML(Rails.root.join('spec/fixtures/incoming/real/request.xml').read)
  rewrite_body(document) { |body| asking_for_type(body, Fixtures::REAUTHENTICATION_WAIVED_TYPE) }
  @preview_session = create(:preview_session, first_request: document.to_xml)
end

Quand("l'usager ouvre cet espace de prévisualisation") do
  visit preview_session_path(@preview_session.specification.segment, @preview_session.token, locale: 'fr')
end

Alors("l'espace de prévisualisation propose d'utiliser le document ou non") do
  expect(page).to have_css('main h1', text: I18n.t('preview_sessions.show.open.title'))
  expect(page).to have_field('choice', type: 'radio', visible: :all, count: PreviewSession::DECISIONS.size)
end

# The form checks a choice by default, so no browser sends an empty one
# untouched: the radios are cleared as a crafted page would leave them.
Quand('il envoie le choix sans en avoir fait aucun') do
  page.execute_script("document.querySelectorAll('input[name=\"choice\"]').forEach((radio) => { radio.checked = false; })")
  click_button I18n.t('preview_sessions.show.open.submit')
end

Alors("l'espace de prévisualisation dit qu'un choix manque") do
  expect(page).to have_css('.fr-message--error', text: I18n.t('preview_sessions.show.open.choice_missing'))
end

# The errors as production shows them, as `spec/requests/error_pages_spec.rb`
# has them: the test environment otherwise renders its diagnostic page.
Étantdonné('un déploiement qui affiche ses pages d\'erreur au visiteur') do
  production = Rails.application.env_config.merge(
    'action_dispatch.show_exceptions' => :all, 'action_dispatch.show_detailed_exceptions' => false,
  )
  allow(Rails.application).to receive(:env_config).and_return(production)
end

Quand('un visiteur ouvre une adresse que le site ne sert pas') do
  visit '/nexiste-pas'
end

Alors('la page {string} du site s\'affiche') do |title|
  expect(page).to have_css('header.fr-header')
  expect(page).to have_css('main#contenu h1', text: title)
end

Alors("l'accueil de l'espace d'administration s'affiche") do
  expect(page).to have_current_path(admin_root_path)
  expect(page).to have_css('h1', text: I18n.t('admin.home.show.heading'))
end

# The warning badge of the journal, which a list of failures alone never shows.
Étantdonné("une réponse à l'issue inconnue") do
  create(:audit_event, event_type: 'answer_outcome_unknown', exchange_id: SecureRandom.uuid)
end

Alors("le journal affiche la réponse à l'issue inconnue") do
  expect(page).to have_css('.fr-badge', text: /#{Regexp.escape(I18n.t('admin.journal.event_types.answer_outcome_unknown'))}/i)
end

Alors('axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1') do
  violations = AccessibilityAudit.new(page).violations

  expect(violations).to be_empty, violations.join("\n")
end

# The card is a frame of the procedure's page, which an audit of the page does
# not enter.
Alors('axe-core ne relève dans la carte de demande aucune violation des niveaux A et AA de WCAG 2.1') do
  violations = within_card { AccessibilityAudit.new(page).violations }

  expect(violations).to be_empty, violations.join("\n")
end
