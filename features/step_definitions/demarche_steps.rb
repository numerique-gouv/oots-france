ParameterType(name: 'joueur', regexp: /l'administrateur|le visiteur/, transformer: ->(joueur) { joueur },
  use_for_snippets: false)

Étantdonné('l\'administrateur de démonstration connecté à l\'espace d\'administration') do
  @navigateur = DemoBrowser.new(procedure_url)
  @navigateur.sign_in

  # Said here rather than left to fail further on: every following step would
  # otherwise fail on the login page, which names the symptom and not the cause.
  expect(@navigateur.current_url).not_to include('/admin/session/new'),
    "Connexion refusée sans ProConnect : #{@navigateur.body}"
end

Quand('l\'administrateur ouvre la démarche de démonstration') do
  @navigateur.visit('/admin/demo')
end

# The card of one line, chosen from the screen that offers both: every page of
# the walk after it lives under that line's segment, and the steps below
# compose their addresses on it.
Quand('{joueur} choisit la version {string}') do |_joueur, carte|
  @navigateur.visit(racine_de_la_demarche)
  @navigateur.choose_card(carte)
  @ligne = EdmSpecification.from_segment("v#{carte.delete_prefix('OOTS ')}")
end

# The entry of one procedure, chosen from the screen that follows the line:
# every page of the walk after it lives under its code too.
Quand('{joueur} choisit la démarche {string}') do |_joueur, code|
  @navigateur.choose_procedure(code)
  @demarche = code
end

Quand('il choisit le bouton du faux FranceConnect+') do
  @navigateur.start_identification('fake')
end

Alors('l\'administrateur arrive sur la page de choix du pays') do
  expect(@navigateur.title).to eq('Choose your country')
end

Quand('l\'administrateur choisit le pays {string}') do |code|
  @navigateur.choose('country', code)
end

Quand('l\'administrateur choisit l\'identité de test {string}') do |cle|
  @navigateur.choose('identity', cle)
end

Quand('l\'administrateur consent à la transmission de ses données') do
  @navigateur.choose('consent', 'yes')
end

# The whole flow, for the scenarios that are about what comes after it.
Quand('{joueur} s\'identifie avec l\'identité de test {string}') do |_joueur, cle|
  @navigateur.visit(adresse_de_la_demarche)
  @navigateur.start_identification('fake')
  @navigateur.choose('country', 'DK')
  @navigateur.choose('identity', cle)
  @navigateur.choose('consent', 'yes')
end

ENTERED_IDENTITY_FIELDS = {
  'prénom' => 'given_name', 'nom' => 'family_name', 'date de naissance' => 'birthdate',
  'identifiant eIDAS' => 'national_part'
}.freeze

Quand('{joueur} s\'identifie en saisissant cette identité sous le pays {string}:') do |_joueur, code, table|
  @navigateur.visit(adresse_de_la_demarche)
  @navigateur.start_identification('fake')
  @navigateur.choose('country', code)
  @navigateur.enter_identity(table.rows_hash.transform_keys { |name| ENTERED_IDENTITY_FIELDS.fetch(name) })
  @navigateur.choose('consent', 'yes')
end

# The heading is the procedure's, as on the home page: the two are one journey.
Alors('{joueur} arrive sur la page des justificatifs') do |_joueur|
  expect(@navigateur.current_url).to end_with(adresse_de_la_demarche('documents'))
  expect(@navigateur.title).to include(@demarche)
end

Alors('la page affiche {string} : {string}') do |intitule, valeur|
  expect(@navigateur.rows).to include(intitule => valeur)
end

# The level wears a badge and no row, being the whole of what the authentication
# adds to the identity above it.
Alors('la page affiche le niveau de garantie {string}') do |niveau|
  expect(@navigateur.badges).to include(niveau)
end

# CA4: the attributes of the identity are shown, never typed. Scoped to the
# card that holds them: the page carries a form of its own, the one the button
# submits.
Alors('la page affiche l\'identité sans aucun champ de saisie') do
  card = Nokogiri::HTML(@navigateur.body).css('.identity-card')
  expect(card.css('input:not([type=hidden]), select, textarea')).to be_empty
end

# The `sub` is a pseudonym of FranceConnect+'s own, per service provider:
# showing it beside a missing eIDAS identifier would invite taking it for one.
Alors('la page n\'affiche pas le pseudonyme que FranceConnect+ a donné à l\'usager') do
  expect(@navigateur.body).not_to match(/\h{64}v1/)
end

Alors('la page n\'affiche ni le sexe ni le lieu de naissance') do
  expect(@navigateur.rows.keys).not_to include(
    I18n.t('components.identity_card.attributes.gender'),
    I18n.t('components.identity_card.attributes.place_of_birth'),
  )
end

Quand('il se déconnecte de l\'espace d\'administration') do
  @navigateur.sign_out
end

# The button of the identity card, or the one on the line of the trail: both
# submit to the address of the walk held, and leave the console's session open.
Quand('il se déconnecte de FranceConnect+') do
  @navigateur.submit_to(adresse_de_la_demarche('identification'))
end

Alors('la ligne du fil d\'Ariane affiche le bouton de déconnexion de FranceConnect+ au nom de {string}') do |nom|
  button = Nokogiri::HTML(@navigateur.body).at_css('.fr-breadcrumb').ancestors('.fr-grid-row').first&.at_css('form button')

  expect(button&.text&.squish).to eq(nom)
  expect(button['aria-label']).to eq(I18n.t('components.demo_breadcrumbs.sign_out', name: nom))
end

Alors('FranceConnect+ le ramène sur l\'accueil de la démarche, qui affiche {string}') do |alerte|
  expect(@navigateur.current_url).to end_with(adresse_de_la_demarche)
  expect(@navigateur.body).to include(alerte)
end

Alors('FranceConnect+ le ramène sur la page de déconnexion de la démarche') do
  expect(@navigateur.current_url).to include('/demo/franceconnect/retour_deconnexion')
  expect(@navigateur.title).to eq(I18n.t('france_connect.retour_deconnexion.title'))
  expect(@navigateur.body).to include('session FranceConnect+ est close')
end

Quand('il se reconnecte à l\'espace d\'administration') do
  @navigateur.sign_in
end

Quand('il ouvre la page des justificatifs de la démarche') do
  @navigateur.visit(adresse_de_la_demarche('documents'))
  live_page_stale!
end

Alors('l\'administrateur arrive sur l\'écran du choix de la version, sans identité') do
  expect(@navigateur.current_url).to end_with('/admin/demo')
end

# Requirement 27 of chapter 1 §2. The values come from the real directories, so
# the scenario asserts that they are there — not what they say, which Brussels
# may change without telling us. The card the scenario names, the one it is
# about to ask, names its provider and its evidence type in the one sentence
# that stands between the rule and the button, and each value wears the mark of
# what the directories publish.
Alors('la page des justificatifs affiche le fournisseur et le type de justificatif de la carte {string}') do |carte|
  expect(@navigateur.current_url).to end_with(adresse_de_la_demarche('documents'))
  live_documents_page

  nommes = within_live_card(carte) do
    live_card_document.css('.requirement-card__actions .directory-value').map { |valeur| seen(valeur) }
  end

  expect(nommes.size).to eq(2)
  expect(nommes).not_to include('')
end

# Chapter 1 §3.3: this click is where the user says explicitly that the
# Once-Only Technical System is to be used, and nothing leaves without it. A
# procedure resting on several requirements offers one button per card. The
# mark is taken before the click and not after: the log is the server's and a
# previous run leaves its own events in it, so what this scenario opened is what
# was written past this point.
Quand('l\'usager confirme la demande de la carte {string}') do |carte|
  @journal_avant = ServerAuditEvent.maximum(:id).to_i
  live_documents_page
  within_live_card(carte) { find('.card-request__button button:not([disabled])', match: :first).click }
end

# The next document of a combination: its block offers the only button of the
# card once the one before it is delivered. The mark of the first click stays,
# so that the log is read for the whole combination.
Quand('l\'usager demande le document suivant de la carte {string}') do |carte|
  @depart_de_la_requete = nil
  live_documents_page
  within_live_card(carte) do
    find('.card-request__button button:not([disabled])', match: :first, wait: LiveCardPage::PATIENCE).click
  end
end

# Added from the list under the cards of the procedure: the page comes back
# carrying the new card, whether or not the Evidence Broker ties its
# requirement to the procedure.
Quand('l\'usager ajoute la carte {string} à la page des justificatifs') do |carte|
  @navigateur.add_card(adresse_de_la_demarche('cartes'), carte)
  live_page_stale!

  expect(@navigateur.current_url).to include(adresse_de_la_demarche('documents'))
end

# The list answers with the card alone, which holds the choice until the page
# is asked for again: the steps that follow click in the same page.
Quand('l\'usager choisit {string} sur la carte {string}') do |type, carte|
  live_documents_page
  within_live_card(carte) do
    field = find_field(I18n.t('components.card_requirement_card.combination_label'), wait: LiveCardPage::PATIENCE)
    awaiting_the_card_answer(field) { field.find('option', exact_text: type).select_option }
  end
end

# The click answers with the zone it was made in, saying the request is out. The
# state is deliberately not asserted beyond that — the exchange is already on
# its way, and what the correspondent has answered by the time this renders is
# not this scenario's business.
#
# The zone is recognised by what it declares of itself and not by its wording:
# the sentences around it name the document that was asked for, which the real
# directories publish and Brussels may rewrite without telling us.
Alors('la page des justificatifs affiche que la demande de l\'usager est en cours') do
  live_documents_page
  zones = live_frames.map { |frame| within_frame(frame) { live_card_document.at_css('.card-request__body') } }

  expect(zones.compact.pluck('data-polling')).to include('true')
end

# The procedure is a registered requester like any other, and the log names it
# under its own SIRET — C1's, distinct from C4's.
Alors('le journal des échanges contient le départ de la requête, envoyée par la démarche de démonstration') do
  depart = depart_de_la_requete

  expect(depart.evidence_requester_id).to eq(Demo::Entrance::CONSOLE.requester_id)
  expect(depart.procedure_code).to eq(@demarche)
  expect(depart.country_code).to eq('FR')
end

# The beneficiary token went through the contract, was opened, and its content
# reached the message: the only place the whole chain is visible end to end.
Alors('cette requête contient l\'identité que FranceConnect+ a donnée à la démarche') do
  corps = depart_de_la_requete.regrep_body

  expect(corps).to include('Sørensen', 'Freja Marie', '2001-04-17', 'Substantial')

  # Sur sa forme et non sur sa valeur : le faux FranceConnect+ tire le pseudonyme
  # d'un digest et d'un secret qu'il tire au démarrage, donc une valeur écrite ici
  # ne s'y trouverait jamais, et l'assertion serait vraie quoi qu'il arrive.
  expect(corps).not_to match(/\h{64}v1/)
end

# `R-EDM-REQ-S010` (FATAL) and chapter 4.5.1 §2.7: the slot is true, and the
# `IssueDateTime` does not depart from the instant of the confirmation.
Alors('cette requête déclare que l\'usager a demandé le justificatif') do
  document = Nokogiri::XML(depart_de_la_requete.regrep_body)
  rim = { 'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0' }

  expect(document.at_xpath('//rim:Slot[@name="ExplicitRequestGiven"]//rim:Value', rim).text).to eq('true')

  emise = Time.zone.parse(document.at_xpath('//rim:Slot[@name="IssueDateTime"]//rim:Value', rim).text)
  expect(emise).to be_within(1.minute).of(Time.current)
end

# The log is written by the server, in a database the scenario does not share,
# and `SendToGateway` writes it after submitting to the gateway — hence the wait
# every outcome of these scenarios goes through.
# The console's page of the exchange the click opened, which says the line it
# was conducted in.
Alors('la fiche de cet échange affiche la démarche {string}') do |code|
  @navigateur.visit("/admin/journal/exchanges/#{depart_de_la_requete.exchange_id}")

  # Under the flag of the country asked, which the row carries before the code.
  expect(@navigateur.rows.fetch(I18n.t('admin.journal.exchanges.attributes.procedure')).split.last).to eq(code)
end

Alors('la fiche de cet échange affiche la version {string}') do |version|
  @navigateur.visit("/admin/journal/exchanges/#{depart_de_la_requete.exchange_id}")

  expect(@navigateur.rows).to include(I18n.t('admin.journal.exchanges.attributes.specification') => version)
end

Alors('la carte d\'identité de la page des justificatifs affiche l\'identifiant eIDAS {string}') do |identifiant|
  ligne = Nokogiri::HTML(@navigateur.body).css('.identity-card__eidas').text.squish

  expect(ligne).to end_with(identifiant)
end

# The subject is a definition list nested in the row of the event, which
# `DemoBrowser#rows` does not descend into.
Alors(
  'la fiche de ce départ au journal des événements affiche l\'identifiant eIDAS {string} dans le sujet du justificatif',
) do |identifiant|
  @navigateur.visit("/admin/journal/events/#{depart_de_la_requete.id}")
  sujet = Nokogiri::HTML(@navigateur.body).css('dl.evidence-subject dt').to_h do |terme|
    [terme.text.strip, terme.next_element.text.strip]
  end

  expect(sujet).to include(I18n.t('components.evidence_subject.fields.eidas_identifier') => identifiant)
end

# As the acceptance publishes it under `00`: docs/test_e2e.md records where.
EVIDENCE_TYPE_CLASSIFICATIONS = {
  'FR - Test Evidence Type' =>
    'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/869a6748-bfc5-4de6-a0b4-ec0420f6b6a4',
  'FR - Test Evidence Type for abroad' =>
    'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/9bc466ca-d785-4b20-a5e2-0da1c0b9e931',
  'FR - Student status (MESRI)' =>
    'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/4daaf228-43fd-43fc-9148-a416c9a22464',
  'FR - Test Evidence Type not held' =>
    'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/0a4cf159-133d-4ca7-91a7-749f9a1cc3e3',
  'FR - Test without evidence match (TC18)' =>
    'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/11cb64a4-6134-4b0e-aa6b-4a90250924ab',
}.freeze

Alors('cette requête demande le type de justificatif {string}') do |titre|
  expect(depart_de_la_requete.evidence_type_id).to eq(EVIDENCE_TYPE_CLASSIFICATIONS.fetch(titre))
end

# Chapter 4.5.1 §3.5: the distribution the request asked for, read in the
# message that left, with the place of birth FranceConnect+ gave the procedure.
Alors('cette requête ne demande que {string}, et porte le lieu de naissance {string}') do |format, lieu|
  document = Nokogiri::XML(depart_de_la_requete.regrep_body)
  sdg = { 'sdg' => 'http://data.europa.eu/p4s' }

  expect(document.xpath('//sdg:DistributedAs/sdg:Format', sdg).map(&:text)).to eq([format])
  expect(document.at_xpath('//sdg:PlaceOfBirth', sdg)&.text).to eq(lieu)
end

# The selector of the header, whose choice a cookie keeps for every page after.
Quand('l\'administrateur choisit l\'anglais dans l\'en-tête') do
  @navigateur.visit("/admin/demo?#{ChosenLanguage::PARAMETER}=en")
end

# The callout and not its link: where the correspondent asked for a `POST`, the
# way to the preview space is a form.
Alors('la page des justificatifs ne présente aucun lien vers l\'espace de prévisualisation') do
  live_documents_page(again: true)

  expect(acces_a_la_previsualisation).to be_empty
end

# Waited for as the link is: the correspondent asks for its preview on another
# connection. One access in the whole page, the card being the only one asked.
Alors('la page des justificatifs présente un seul lien vers l\'espace de prévisualisation') do
  patiente_jusqu_a('la page des justificatifs présente le lien vers l\'espace de prévisualisation') do
    lien_de_depart.present?
  end

  expect(acces_a_la_previsualisation.size).to eq(1)
end

# Each document is one exchange, and its preview a second request under the
# same exchange (chapter 4.9 §2 step 12): exchanges are what is counted.
Alors('le journal des échanges contient {int} requête(s) envoyée(s) par la démarche de démonstration pour la carte') do |nombre|
  depart_de_la_requete

  expect(departs_de_la_demarche.pluck(:exchange_id).uniq.size).to eq(nombre)
end

# Chapter 4.4 §4.3.2: the `ConversationId` « SHOULD be reused for combined
# flows ».
# The card names no `conversationId`, and OOTS-France draws one per request
# (chapter 4.7 §2.5.1).
Alors('le journal des échanges contient {int} requête(s) envoyée(s) par la démarche de démonstration pour la carte, chacune sous sa propre conversation, pour les types :') do |nombre, table|
  departs = departs_de_la_demarche.to_a

  expect(departs.map(&:exchange_id).uniq.size).to eq(nombre)
  expect(departs.map(&:conversation_id).uniq.size).to eq(nombre)
  expect(departs.map(&:evidence_type_id).uniq).to eq(table.hashes.map { |row| EVIDENCE_TYPE_CLASSIFICATIONS.fetch(row.fetch('type')) })
end

Alors('la page des justificatifs affiche {int} fois {string}') do |nombre, texte|
  attend_sur_la_page_des_justificatifs(texte)

  expect(live_cards_text.scan(texte).size).to eq(nombre)
end

# Chapter 4.9 §5: the card becomes the departure page once it has confirmed
# the preview the correspondent asked for, which it does the first time it
# reads that state. The correspondent answers on another connection, so the
# card is read until it presents the link.
#
# The preview space is France's own, on the same host: the steps of
# `preview_steps.rb` walk it through `DemoBrowser`, which keeps the operator's
# session for the way back.
Quand('l\'usager suit le lien que la page des justificatifs lui présente vers l\'espace de prévisualisation') do
  live_documents_page
  patiente_jusqu_a('la page des justificatifs présente le lien vers l\'espace de prévisualisation') do
    lien_de_depart.present?
  end

  @lien_de_depart = lien_de_depart
  @space_browser = @navigateur
  @navigateur.follow_address(@lien_de_depart)
end

# Chapter 4.9 v1.2.3 §5: « Add the return address, in encoded form, as a value
# of the "returnurl" query parameter », with `returnmethod`.
Alors('ce lien contient l\'adresse de retour dans {string} et sa méthode dans {string}') do |adresse, methode|
  query = Rack::Utils.parse_query(URI.parse(@lien_de_depart).query)

  expect(query[adresse]).to start_with("#{oots_france_url}/retour/")
  expect(query[methode]).to eq('GET')
end

# The way back is known once the second request has reached the space, which
# runs in parallel with the visit (chapter 4.9 §2 step 12): the space is asked
# again until it sends the user back to the procedure.
Quand('l\'usager est ramené à sa démarche') do
  patiente_jusqu_a('l\'espace de prévisualisation ramène l\'usager à sa démarche') do
    next true if de_retour_sur_la_demarche?

    @navigateur.follow_address(@lien_de_depart)
    de_retour_sur_la_demarche?
  end
end

# Where no document matches the user, the space does not send them back on its
# own: they read the page, then take the button. On 2.0 the button appears
# once the second request has reached the space, so the address is opened
# again until it does.
Quand('l\'usager revient à sa démarche par le bouton de l\'espace de prévisualisation') do
  patiente_jusqu_a('l\'espace de prévisualisation présente le bouton de retour à la démarche') do
    next true if bouton_de_retour.present?

    @navigateur.follow_address(@lien_de_depart)
    bouton_de_retour.present?
  end

  @navigateur.follow_address(bouton_de_retour)
end

def bouton_de_retour = @navigateur.links('[data-controller=preview-return] a.fr-btn').first

Alors('le journal des échanges contient la seconde requête et la réception d\'une réponse sans justificatif') do
  depart_de_la_requete
  patiente_jusqu_a('le journal porte la réponse à la seconde requête') { journal.exists?(event_type: 'response_received') }

  expect(journal.where(event_type: 'request_sent').count).to eq(2)
  expect(journal.where(event_type: 'response_received').pluck(:evidence_digest)).to eq([nil])
end

Alors('l\'usager arrive sur la page des justificatifs, qui reçoit l\'échange et la conversation') do
  arrivee = URI.parse(@navigateur.current_url)

  expect(arrivee.path).to eq(adresse_de_la_demarche('documents'))
  expect(Rack::Utils.parse_query(arrivee.query))
    .to include('exchange' => depart_de_la_requete.exchange_id, 'conversation' => be_present)
end

# The document comes back on another connection. The cards read the state
# again on their own, and the page is reopened only now and then — the way
# back from the preview space lands in `DemoBrowser`, and a card learns its
# exchange from the page only once the token route has registered it, a few
# seconds after the click. Reopening it at each turn would catch every card
# still resuming.
Alors('la page des justificatifs affiche {string}') do |texte|
  attend_sur_la_page_des_justificatifs(texte)
end

Alors('la page des justificatifs affiche qu\'aucun document n\'a été envoyé à la démarche') do
  attend_sur_la_page_des_justificatifs(I18n.t('components.card_request_zone.declined_title'))
end

RELOAD_EVERY = 15

def attend_sur_la_page_des_justificatifs(texte)
  reloaded_at = Time.current
  live_documents_page
  patiente_jusqu_a("la page des justificatifs affiche « #{texte} »") do
    next true if live_cards_text.include?(texte)

    if Time.current - reloaded_at > RELOAD_EVERY
      reloaded_at = Time.current
      live_documents_page(again: true)
    end
    false
  end
end

# The way to the preview space a card presents: a link, or a form where the
# correspondent asked for a `POST`.
def acces_a_la_previsualisation
  live_frames.flat_map do |frame|
    within_frame(frame) { live_card_document.css('.card-request__preview a, .card-request__preview form').to_a }
  end
end

def lien_de_depart = acces_a_la_previsualisation.find { |acces| acces.matches?('a.fr-btn') }&.[]('href')

def de_retour_sur_la_demarche? = URI.parse(@navigateur.current_url).path == adresse_de_la_demarche('documents')

# An address of the walk, under the segments of the line and the procedure the
# scenario chose.
def adresse_de_la_demarche(page = nil)
  raise 'Aucune version choisie : le pas « choisit la version » précède celui-ci.' if @ligne.nil?
  raise 'Aucune démarche choisie : le pas « choisit la démarche » précède celui-ci.' if @demarche.nil?

  [racine_de_la_demarche, @ligne.segment, @demarche, page].compact.join('/')
end

# The entrance the scenario walks: the console's unless the scenario began as
# a visitor of the public site.
def racine_de_la_demarche = @racine || '/admin/demo'

def requeteur_de_la_demarche = (@racine ? Demo::Entrance::PUBLIC : Demo::Entrance::CONSOLE).requester_id

# The departure this scenario opened, found by the requester it was sent under
# rather than by an identifier read off a screen: the procedure keeps its
# exchange in its own register, which no route publishes, and the log is where
# the scenario can see it.
def depart_de_la_requete
  @depart_de_la_requete ||= begin
    patiente_jusqu_a('le journal porte le départ de la requête de la démarche de démonstration') do
      departs_de_la_demarche.exists?
    end

    departs_de_la_demarche.last.tap { |depart| @exchange_id = depart.exchange_id }
  end
end

def departs_de_la_demarche
  ServerAuditEvent
    .where(event_type: 'request_sent', evidence_requester_id: requeteur_de_la_demarche)
    .where(id: (@journal_avant.to_i + 1)..)
    .order(:id)
end
