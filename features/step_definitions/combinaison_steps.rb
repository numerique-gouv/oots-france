# The two evidence types of « Compound test evidence », the combination Greece
# publishes for « (TEST) Test Requirement » in `eb_evidence_types_el`, by the
# title the card shows: what the contract receives in `idTypeJustificatif`, and
# the exchange the double opens for each.
GREEK_COMBINED_TYPES = {
  'Projectathon test evidence' => '8b3b6a31-9b62-48d7-8926-997df4f91bb5',
  'Simple test evidence' => '8b0aeabd-a0fd-4c62-bb15-71282fbf5992',
}.freeze
GREEK_EXCHANGES = {
  'Projectathon test evidence' => 'aaaaaaaa-0000-4000-8000-0000000000b1',
  'Simple test evidence' => 'aaaaaaaa-0000-4000-8000-0000000000c1',
}.freeze

# The three lists of the capture, by the words a scenario names them with.
GREEK_LISTS = {
  'Simple test evidence' => '41486aa9-ecc4-48ea-b097-4f7329e21218',
  'Projectathon test evidence' => 'f9e8ba9d-b82b-4ced-b697-ebd153262a6d',
  'Compound test evidence' => 'e9bb55fc-e744-493d-ab9d-055f9c7e1d28',
}.freeze

EVIDENCE_TYPE_LIST = %r{<sdg:EvidenceTypeList>.*?</sdg:EvidenceTypeList>}m

# Greece as the capture has it — each type on its own list, then the two on
# « Compound test evidence » —, the question on « Projectathon test evidence »,
# answered `TC03`, and « Simple test evidence » named without one. Each type
# opens its own exchange at the contract.
Étantdonné("la Grèce publiant {string} pour l'exigence de la carte") do |combination|
  GREEK_LISTS.fetch(combination)
  stub_greek_combination
  reload_the_page
end

# The capture rebuilt from its own lists, each row one of them: as published,
# without its `sdg:Name`, under another jurisdiction, or a `NoMatch` in place.
# Its signature doubled: a capture is signed over its bytes.
Étantdonné("la Grèce publiant pour l'exigence de la carte les listes :") do |table|
  stub_greek_combination
  stub_directory_signature
  body = common_services_answer('eb_evidence_types_el').first
  lists = table.hashes.map { |row| greek_list(body, row.fetch('liste')) }
  first = body.index(EVIDENCE_TYPE_LIST)
  last_start = body.rindex(EVIDENCE_TYPE_LIST)
  last = last_start + body[last_start..][EVIDENCE_TYPE_LIST].size

  stub_directory_body('eb', 'evidence-types-by-requirement', body[...first] + lists.join + body[last..], country: 'EL')
  reload_the_page
end

# The acceptance environment asks a question on « Projectathon test evidence »;
# its answer to `TC03` is served here to the query that asks nothing, so that
# the provider is named without one.
Étantdonné('la Grèce désignant sans question le fournisseur de {string}') do |_title|
  stub_dsd_for_greece(common_services_answer('dsd_data_services_el_8b3b6a31_tc03'))
end

Étantdonné('aucun fournisseur publié en Grèce pour {string}') do |title|
  stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_aucun_service_fr', evidence_type: greek_type_id(title))
end

Étantdonné('le contrat refusant la demande de {string}') do |title|
  stub_evidence_request_for_type(greek_type_id(title), nil, status: 422, error: 'EB:ERR:0001')
end

# Each exchange of the combination asking for a preview, and the contract
# handing the link the zone presents once it has confirmed it.
Étantdonné('le fournisseur demandant une prévisualisation pour chaque document de la combinaison') do
  GREEK_EXCHANGES.each_value do |exchange|
    stub_exchange_state(exchange, statut: 'preview_required', adressePrevisualisation: PREVIEW_SPACE)
    stub_preview_confirmation(exchange, adressePrevisualisation: PREVIEW_SPACE)
  end
end

Quand("l'usager clique sur {string} dans le bloc de {string}") do |label, title|
  within_card { within(zone_block(title)) { click_button label, exact: true } }
end

# The zone re-asks its own address while a block waits, and each time the
# contract is asked the state of that block's exchange: two more such readings
# are two polls the zone has answered.
Quand('la zone a interrogé deux fois de plus son adresse') do
  readings = -> { state_readings(GREEK_EXCHANGES.fetch('Projectathon test evidence')) }
  seen = readings.call

  wait_until('La zone ne réinterroge pas son adresse.', seconds: INTERVAL * 4) { readings.call >= seen + 2 }
end

# The contract redirects the user back to the address the card gave it in its
# confirmation, with the two identifiers of the exchange, once it has recorded
# the return — what the return address of France does once the preview space
# hands the user back.
Quand("l'espace de prévisualisation ramène l'usager par l'adresse de retour de la demande de {string}") do |title|
  resume = URI(confirmed_resume_location(GREEK_EXCHANGES.fetch(title)))
  query = Rack::Utils.parse_query(resume.query)
    .merge('echange' => GREEK_EXCHANGES.fetch(title), 'conversation' => DemoContractStubs::ACCEPTED_CONVERSATION)

  Card::Request.returned!(GREEK_EXCHANGES.fetch(title))
  await_registered_exchanges
  visit "#{resume.path}?#{query.to_query}"
  await_cards
  mark_the_page
end

# The contract publishes the exchange `delivered`, the document held by France
# until the procedure withdraws it.
Quand('le justificatif de {string} est remis') do |title|
  stub_exchange_state(asked_exchange(title), statut: 'delivered', format: 'application/pdf',
    documentARetirerAvant: 1.hour.from_now.iso8601)
end

# The empty list of chapter 4.9 §1, which the contract reports as `declined`.
Quand("l'usager écarte le document de {string} sur l'espace de prévisualisation") do |title|
  stub_exchange_state(GREEK_EXCHANGES.fetch(title), statut: 'declined')
end

# Asking again is a new exchange (chapter 4.4 §4.1): the contract opens another
# for whatever is asked of this type next.
Quand('le fournisseur refuse la demande de {string}') do |title|
  stub_exchange_state(GREEK_EXCHANGES.fetch(title), statut: 'failed', codeErreur: 'EDM:ERR:0003')
  stub_evidence_request_for_type(greek_type_id(title), SECOND_EXCHANGE)
  (@asked_again ||= {})[title] = SECOND_EXCHANGE
  stub_exchange_state(SECOND_EXCHANGE, statut: 'pending')
end

Quand('chaque demande de la combinaison est refusée') do
  GREEK_EXCHANGES.each_value { |exchange| stub_exchange_state(exchange, statut: 'failed', codeErreur: 'EDM:ERR:0003') }
end

Quand('le fournisseur répond à la demande de {string} par une réponse différée') do |title|
  stub_exchange_state(GREEK_EXCHANGES.fetch(title), statut: 'deferred', dateDisponibilite: '2026-10-23T14:05:00+02:00')
end

Alors("la liste des combinaisons de la carte offre, dans l'ordre :") do |table|
  offered = within_card { find_field(combination_label).all('option').map(&:text) }

  expect(offered.reject { |text| text == combination_prompt }).to eq(table.hashes.pluck('combinaison'))
end

# The two names requirement 27 of chapter 1 §2 has shown before any request,
# for each type of the combination.
Alors('la carte nomme, ligne par ligne :') do |table|
  expected = table.hashes.map { |row| "#{row.fetch('type')} auprès de #{row.fetch('fournisseur')}" }

  within_card do
    expect(page).to have_css(CARD_LINE, count: expected.size)
    wait_until(-> { "La carte nomme #{all(CARD_LINE).map { |line| said_by(line) }}." }) do
      all(CARD_LINE).map { |line| said_by(line) } == expected
    end
  end
end

Alors('la ligne de {string} pose la question {string}') do |title, question|
  within_card { expect(card_line(title)).to have_css('[data-demo-card-question]', text: question) }
end

Alors('la ligne de {string} affiche {string}') do |title, sentence|
  within_card do
    resolution = -> { said_by(card_line(title).find('[data-demo-card-target~="resolution"]')) }

    wait_until(-> { "La ligne de #{title} affiche « #{resolution.call} »." }) { resolution.call.include?(sentence) }
  end
end

# Chapter 4.4 §4.3.2: the `ConversationId` « SHOULD be reused for combined
# flows ».
Alors("le contrat a reçu, dans l'ordre et sous la même conversation, les demandes :") do |table|
  expected = table.hashes.map { |row| greek_type_id(row.fetch('type')) }

  wait_until("Le contrat n'a pas reçu les #{expected.size} demandes attendues.") { every_demand.size >= expected.size }
  expect(every_demand.map { |demand| demand_body(demand)['idTypeJustificatif'] }).to eq(expected)
  expect(conversations_asked.uniq.size).to eq(1)
end

Alors("le contrat n'a reçu de demande que pour {string}") do |title|
  expect(every_demand.map { |demand| demand_body(demand)['idTypeJustificatif'] }).to eq([greek_type_id(title)])
end

Alors("la zone affiche, dans l'ordre :") do |table|
  within_card do
    expect(page).to have_css(ZONE_BLOCK, count: table.hashes.size)
    table.hashes.each_with_index do |row, index|
      block = all(ZONE_BLOCK)[index]
      expect(said_by(block.find('.demo-request__rank'))).to eq(row.fetch('rang'))
      expect(said_by(block.find('.demo-request__type'))).to end_with(row.fetch('type'))
      expect(block).to have_text(row.fetch('état'))
    end
  end
end

Alors("la zone n'affiche ni rang ni attente d'un document précédent") do
  within_card do
    expect(page).to have_css(ZONE_BLOCK, count: 1)
    expect(page).to have_no_css('.demo-request__rank')
    expect(page).to have_no_text(I18n.t('components.demo_request_zone.queued'))
  end
end

Alors("le bloc de {string} n'offre aucun bouton") do |title|
  within_card { expect(zone_block(title)).to have_no_button }
end

# A link or a form, as the correspondent asked: either is an access to its
# space, and chapter 4.9 §6 has one per request.
Alors('la carte présente un seul lien vers un espace de prévisualisation') do
  within_card { expect(find(CARD)).to have_css(PREVIEW_ACCESS, count: 1) }
end

Alors('la carte ne présente aucun lien vers un espace de prévisualisation') do
  within_card { expect(find(CARD)).to have_no_css(PREVIEW_ACCESS) }
end

Alors('la zone affiche {string} au-dessus de ses blocs') do |sentence|
  within_card { expect(page).to have_css("#{BODY} > .demo-request__complete:first-child", text: sentence) }
end

# The document route of the contract, under the exchange its type was asked
# in.
Alors('le bloc de {string} ouvre le justificatif de son type') do |title|
  link = within_card { zone_block(title).find_link(I18n.t('components.demo_request_zone.open'))[:href] }

  expect(URI(link).path).to eq("#{DemoContractStubs::PATH}/#{asked_exchange(title)}/document")
end

Alors('le bloc de {string} affiche {string}') do |title, sentence|
  within_card { expect(zone_block(title)).to have_text(sentence) }
end

Alors("le bloc de {string} n'affiche pas {string}") do |title, sentence|
  within_card { expect(zone_block(title)).to have_no_text(sentence) }
end

CARD_LINE = '[data-demo-card-line]'.freeze
ZONE_BLOCK = '[data-demo-request-block]'.freeze
PREVIEW_ACCESS = '.demo-request__preview a, .demo-request__preview form'.freeze
PREVIEW_SPACE = 'https://ap.example/preview'.freeze

def stub_greek_combination
  stub_greece
  stub_dsd_for_greece(common_services_answer('dsd_classification_requise_el_8b3b6a31'))
  stub_greek_answer({ QUESTIONS.fetch('Projectathon test case') => 'TC03' }, 'dsd_data_services_el_8b3b6a31_tc03')
  stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_el_8b0aeabd',
    evidence_type: greek_type_id('Simple test evidence'))
  GREEK_EXCHANGES.each do |title, exchange|
    stub_evidence_request_for_type(greek_type_id(title), exchange)
    stub_exchange_state(exchange, statut: 'pending')
  end
end

# The exchange the type was last asked in: the one the double opens for it, or
# the one it opens for asking again.
def asked_exchange(title) = (@asked_again || {}).fetch(title) { GREEK_EXCHANGES.fetch(title) }

def greek_type_id(title)
  "https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/EL/#{GREEK_COMBINED_TYPES.fetch(title)}"
end

# One list of the capture, as a row of the scenario names it.
def greek_list(body, row)
  return "<sdg:EvidenceTypeList><sdg:Identifier>rien</sdg:Identifier>#{no_match_declaration}</sdg:EvidenceTypeList>" if
    row.include?('NoMatch')

  title, variant = row.split(', ', 2)
  list = body.scan(EVIDENCE_TYPE_LIST).find { |found| found.include?(GREEK_LISTS.fetch(title)) }

  case variant
  when 'sans nom' then list.gsub(%r{<sdg:Name lang="EN">[^<]*</sdg:Name>}, '')
  when 'sous une autre juridiction'
    list.sub(GREEK_LISTS.fetch(title), 'ailleurs').sub('<sdg:AdminUnitLevel1>EL</sdg:AdminUnitLevel1>',
      '<sdg:AdminUnitLevel1>EL</sdg:AdminUnitLevel1><sdg:AdminUnitLevel2>EL3</sdg:AdminUnitLevel2>')
  else list
  end
end

def card_line(title) = find("#{CARD_LINE}[data-demo-card-line='#{GREEK_COMBINED_TYPES.fetch(title)}']")

def zone_block(title) = find('[data-demo-request-block]', text: title)

def state_readings(exchange)
  # A copy taken in one call: the server thread adds to the registry while it is
  # read, and a hash grown during iteration raises there.
  WebMock::RequestRegistry.instance.requested_signatures.hash.to_a
    .sum { |signature, times| signature.uri.path == "#{DemoContractStubs::PATH}/#{exchange}" ? times : 0 }
end

# Each demand as many times as it was made: `contract_demands` counts two
# identical demands once, and a type asked twice is exactly what these steps
# must see.
def every_demand
  WebMock::RequestRegistry.instance.requested_signatures.hash.to_a
    .flat_map { |signature, times| signature.method == :post && signature.uri.path == DemoContractStubs::PATH ? [signature] * times : [] }
end

# The address the card asked the contract to bring the user back to.
def confirmed_resume_location(exchange)
  confirmation = WebMock::RequestRegistry.instance.requested_signatures.hash.keys
    .find { |signature| signature.method == :post && signature.uri.path == "#{DemoContractStubs::PATH}/#{exchange}/previsualisation" }

  JSON.parse(confirmation.body)['adresseRetour']
end

# What an element says, less what `DirectoryValueComponent` adds for a screen
# reader after each value the directories publish.
def said_by(element) = element.text.gsub(directory_value_meaning, '').squish
