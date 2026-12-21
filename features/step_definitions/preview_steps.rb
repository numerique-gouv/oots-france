# Chapter 4.9 played end to end: a foreign requester forging both requests of
# a preview, and the user following France's address in a browser.

RETURN_ADDRESS = 'https://portail.example/retour'.freeze

def preview_flag(xml) = xml.sub(/(<rim:Slot name="PossibilityForPreview">.*?<rim:Value>)[^<]*/m, '\1true')

def with_slots(xml, slots)
  preview_flag(xml).sub('<rim:Slot name="ExplicitRequestGiven">') { "#{slots}<rim:Slot name=\"ExplicitRequestGiven\">" }
end

def string_slot(name, value)
  %(<rim:Slot name="#{name}"><rim:SlotValue xsi:type="rim:StringValueType">) +
    %(<rim:Value>#{value}</rim:Value></rim:SlotValue></rim:Slot>)
end

def journalled(description, **criteria)
  poll_until(description) { ServerAuditEvent.exists?(**criteria) }

  ServerAuditEvent.find_by!(**criteria)
end

def issued_error
  criteria = @request_id ? { request_id: @request_id } : { exchange_id: @exchange_id }

  journalled('la France ait répondu la prévisualisation', event_type: 'error_sent', **criteria)
end

def space_browser = @space_browser ||= DemoBrowser.new(procedure_url)

# The person France's preview space confirms: the test identity
# `dk-substantial` of the fake FranceConnect+, unless the scenario named another.
# Both requests of a scenario ask for the same type and subject, the ones it named if any.
def previewed_request(**, &)
  @correspondent.request(subject: @subject || FakeCorrespondent::PREVIEWED_BENEFICIARY,
    evidence_type: @evidence_type || FakeCorrespondent::EVIDENCE_TYPE, format: @format, **, &)
end

def student_status = FakeCorrespondent::EVIDENCE_TYPES.fetch('FR - Student status (MESRI)')

Quand('le requêteur étranger envoie une requête qui exige la prévisualisation du statut étudiant de Martin Jacques') do
  @evidence_type = student_status
  @subject = FakeCorrespondent::STUDENT
  @exchange_id = @correspondent.submit(previewed_request { |xml| preview_flag(xml) })
end

Quand(
  'le requêteur étranger envoie une requête qui exige la prévisualisation du statut étudiant de Martin Jacques, en {string}',
) do |format|
  @evidence_type = student_status
  @subject = FakeCorrespondent::STUDENT
  @format = format
  @exchange_id = @correspondent.submit(previewed_request { |xml| preview_flag(xml) })
end

Alors('la page affiche le lien vers le document, sans le statut étudiant') do
  expect(space_browser.body).not_to include('Université Paris Nanterre')
  expect(space_browser.links("a[href$='/document']").size).to eq(1)
  @seen_document = space_browser.fetch(space_browser.links("a[href$='/document']").first)
end

# Neither the sex nor the place: the match waits for FranceConnect+, whatever the flag, and reads both off it.
Quand(
  'le requêteur étranger envoie une requête pour le statut étudiant de Martin Jacques, sans son sexe ni son lieu de naissance',
) do
  @evidence_type = student_status
  @subject = FakeCorrespondent::STUDENT.except(:gender, :place_of_birth)
  @exchange_id = @correspondent.submit(previewed_request)
end

Alors('la page affiche le statut étudiant de l\'usager, sans lien vers un document') do
  expect(space_browser.body).to include('Université Paris Nanterre', '0330023W')
  expect(space_browser.links("a[href$='/document']")).to be_empty
end

Alors('la France envoie le statut étudiant en {string}') do |format|
  expect(second_answer).to have_attributes(evidence_mime_type: format, evidence_digest: be_present)
end

Quand('le requêteur étranger envoie une requête qui exige la prévisualisation') do
  @exchange_id = @correspondent.submit(previewed_request { |xml| preview_flag(xml) })
end

# A correspondent of the line it names: on 1.2 the journal is read by the
# identifier of the request, France minting the exchange (`R-EDM-ebMS-018`).
def submit_in(version, &)
  specification = EdmSpecification.find(version)
  body = previewed_request(specification:, &)
  return @exchange_id = @correspondent.submit(body) if specification == EdmSpecification.preferred

  @request_id = @correspondent.submit_on_the_earlier_line(body)
end

# Chapter 4.7 §2.5.2: on 2.0 the second request reuses the exchange of the first.
def submit_second_in(version, slots)
  specification = EdmSpecification.find(version)
  @second = previewed_request(specification:) { |xml| with_slots(xml, slots) }
  return @correspondent.submit(@second, exchange_id: @exchange_id) if specification == EdmSpecification.preferred

  @correspondent.submit_on_the_earlier_line(@second)
end

Quand('le requêteur étranger envoie en {string} une requête qui exige la prévisualisation') do |version|
  submit_in(version) { |xml| preview_flag(xml) }
end

Quand('le requêteur étranger envoie en {string} une requête qui exige la prévisualisation pour le type {string}') do |version, title|
  @evidence_type = FakeCorrespondent::EVIDENCE_TYPES.fetch(title)
  submit_in(version) { |xml| preview_flag(xml) }
end

Alors('la France répond {string} avec l\'adresse de son espace de prévisualisation') do |code|
  expect(issued_error).to have_attributes(edm_error_code: code, preview_location: start_with(procedure_url))
end

Alors('la France répond {string} avec l\'adresse de son espace et la méthode {string}') do |code, method|
  expect(issued_error).to have_attributes(edm_error_code: code, preview_location: start_with(procedure_url))
  expect(issued_error.regrep_body).to include('PreviewMethod').and include("<rim:Value>#{method}</rim:Value>")
end

Quand('l\'usager (r)ouvre l\'espace de prévisualisation') do
  space_browser.follow_address(issued_error.preview_location)
end

Quand('l\'usager ouvre l\'espace de prévisualisation sans adresse de retour') do
  space_browser.follow_address(issued_error.preview_location)
end

Quand('l\'usager ouvre l\'espace de prévisualisation avec une adresse de retour') do
  space_browser.follow_address(
    "#{issued_error.preview_location}?returnurl=#{CGI.escape(RETURN_ADDRESS)}&returnmethod=GET",
  )
end

# The three pages of the European path of the fake FranceConnect+, which the
# space sent the browser to, and the way back to the space they lead to.
Quand('l\'usager s\'identifie sur l\'espace de prévisualisation avec l\'identité de test {string}') do |key|
  space_browser.choose('country', 'DK')
  space_browser.choose('identity', key)
  space_browser.choose('consent', 'yes')
end

Alors('la page dit que le document ne peut pas être fourni') do
  expect(space_browser.title).to eq(I18n.t('preview_sessions.show.refused.title'))
  expect(space_browser.links("a[href$='/document']")).to be_empty
end

Alors('la page dit qu\'aucun document ne correspond à l\'usager') do
  expect(space_browser.title).to eq(I18n.t('preview_sessions.show.unmatched.title'))
  expect(space_browser.links("a[href$='/document']")).to be_empty
  expect(space_browser.body).not_to include('type="radio"')
end

Alors('la page propose de revenir à l\'adresse de retour') do
  expect(space_browser.links("a[href='#{RETURN_ADDRESS}']").size).to eq(1)
end

Alors('la France répond {string} à la seconde requête, sans adresse de prévisualisation') do |code|
  refused = journalled('la France ait répondu la seconde requête', event_type: 'error_sent',
    request_id: @second.request_id)

  expect(refused).to have_attributes(edm_error_code: code, preview_location: nil)
end

Alors('la page affiche le lien vers le document') do
  expect(space_browser.links("a[href$='/document']").size).to eq(1)
  @seen_document = space_browser.fetch(space_browser.links("a[href$='/document']").first)
end

Quand('l\'usager choisit {string} et valide son choix') do |label|
  decision = PreviewSession::DECISIONS.find { |one| I18n.t("preview_sessions.show.open.#{one}") == label }

  space_browser.choose('choice', decision)
end

Quand('le requêteur étranger envoie la seconde requête avec l\'adresse de l\'espace et une adresse de retour') do
  slots = string_slot('PreviewLocation', issued_error.preview_location) + string_slot('ReturnLocation', RETURN_ADDRESS)
  @second = previewed_request { |xml| with_slots(xml, slots) }

  @correspondent.submit(@second, exchange_id: @exchange_id)
end

Quand('le requêteur étranger envoie en {string} la seconde requête avec l\'adresse de l\'espace') do |version|
  submit_second_in(version, string_slot('PreviewLocation', issued_error.preview_location))
end

Quand(
  'le requêteur étranger envoie en {string} la seconde requête avec l\'adresse de l\'espace et une adresse de retour',
) do |version|
  submit_second_in(version,
    string_slot('PreviewLocation', issued_error.preview_location) + string_slot('ReturnLocation', RETURN_ADDRESS))
end

def second_answer
  journalled('la France ait répondu la seconde requête', event_type: 'response_sent', request_id: @second.request_id)
end

Alors('la France envoie le document que l\'usager a vu') do
  expect(second_answer.evidence_digest).to be_present
  expect(second_answer.evidence_digest).to eq(Digest::SHA256.hexdigest(@seen_document)) if @seen_document
end

Alors('la France envoie une réponse sans justificatif') do
  expect(second_answer).to have_attributes(evidence_digest: nil)
  expect(second_answer.regrep_body).to include('<rim:RegistryObjectList/>')
end

# The way back is known with the choice on 1.2, and once the second request
# has arrived on 2.0: the space is asked again until it sends the user there.
def await_the_return_address
  poll_until('l\'espace ramène l\'usager à l\'adresse de retour') do
    next true if space_browser.current_url == RETURN_ADDRESS

    space_browser.follow_address(issued_error.preview_location)
    space_browser.current_url == RETURN_ADDRESS
  end
end

Alors('l\'espace ramène l\'usager à l\'adresse de retour') { await_the_return_address }

Alors('l\'espace a ramené l\'usager à l\'adresse de retour') { await_the_return_address }

# Chapter 4.9 §2, step 26: on 2.0 the choice is recorded before the second
# request brings the way back, and the page says the procedure will take over.
Alors('l\'espace attend la seconde requête pour ramener l\'usager') do
  expect(space_browser.current_url).not_to eq(RETURN_ADDRESS)
  expect(space_browser.title).to eq(I18n.t('preview_sessions.show.recorded.title'))
  expect(space_browser.body).to include(I18n.t('preview_sessions.return.awaiting'))
end

Alors('la page ne propose plus de choisir') do
  expect(space_browser.title).to eq(I18n.t('preview_sessions.show.recorded.title'))
  expect(space_browser.body).not_to include('type="radio"')
end
