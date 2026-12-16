# The gateway dispatcher pushes notifications on its own schedule, and the AS4
# round trip crosses two queues. Nothing here is instantaneous, so every
# assertion about an outcome polls until it holds or gives up.
MAX_WAIT = 90
POLL_INTERVAL = 1

# Registered in the server's database under every procedure its scenarios ask
# under, each with an exemption from the preview whose basis is the system
# check: the scenarios that play no preview waive it.
Étantdonné('un portail de démarche français déclaré dans l\'annuaire des requêteurs') do
  @requester_id = ENV.fetch('TEST_REQUESTER_ID', '00000000000002')
  registration = ServerRequesterRegistration.register(siret: @requester_id, url: FAKE_REQUESTER_URL,
    procedures: FAKE_REQUESTER_PROCEDURES.index_with { FAKE_REQUESTER_EXEMPTION })
  @requester = EvidenceRequester.french(id: @requester_id, name: registration.name)

  @fake_requester = FakeRequester.new.start(URI.parse(FAKE_REQUESTER_URL).port)
end

Étantdonné('ce portail publie ses clés de signature') do
  expect(Faraday.get("#{FAKE_REQUESTER_URL}/auth/public_keys").status).to eq(200)
end

Quand('le portail demande un justificatif pour la démarche {string}') do |procedure|
  @response = request_evidence(procedure)
end

# Chapter 4.5.1 §3.5 leaves the distribution to the Evidence Requester, and the
# portal may name it.
Quand('le portail demande un justificatif pour la démarche {string} en nommant le format {string}') do |procedure, format|
  @response = request_evidence(procedure, format:)
end

# The student status France serves from the API Particulier sandbox, in JSON
# when the request asks for JSON, to the identity the sandbox knows.
Quand(
  'le portail demande pour la démarche {string} le statut étudiant de Martin Jacques, né à {string}, en nommant le format {string}',
) do |procedure, place, format|
  @response = request_evidence(procedure, format:, evidence_type: EVIDENCE_TYPE_CLASSIFICATIONS.fetch('FR - Student status (MESRI)'),
    beneficiary: STUDENT.merge('placeOfBirth' => place))
end

# Read before any request, without a token: what the directories publish for
# the procedure in the country, and whom a request would address.
Quand('le portail lit la résolution de la démarche {string} pour la France') do |procedure|
  @resolution = Faraday.get("#{oots_france_url}/api/v1/resolution", procedureCode: procedure, countryCode: 'FR')
end

Alors('la résolution nomme un fournisseur pour un type de justificatif de l\'exigence demandée') do
  expect(@resolution.status).to eq(200)

  requirement = JSON.parse(@resolution.body)['requirements'].find { |entry| entry['id'] == REQUESTED_REQUIREMENT }
  @resolved_type = requirement['evidenceTypeLists'].flat_map { |combination| combination['types'] }
    .find { |type| type['status'] == 'requestable' }

  expect(@resolved_type).to include('provider' => include('name' => be_present))
end

Quand('le portail demande ce type de justificatif pour la démarche {string}') do |procedure|
  @response = request_evidence(procedure, evidence_type: @resolved_type['id'], format: @resolved_type['formats'].first)
end

# Chapter 4.4: the conversation identifies the user and their session, and the
# portal is the one that knows two requests are the same person's. It says so by
# naming the same conversation twice.
#
# On the procedure France answers with a deferral, deliberately: what is
# asserted here is what the two requests are given at once, and a scenario that
# also set a delivery going would hand its PDF to the next scenario's requester,
# the two listening on one port. France serves on the type asked for, so no
# other procedure keeps a document from leaving.
Quand('le portail demande deux justificatifs pour le même usager') do
  @first = state_of(request_evidence(ProcedureCode::BIRTH_REGISTRATION, conversation: USER_SESSION))
  @second = state_of(request_evidence(ProcedureCode::BIRTH_REGISTRATION, conversation: USER_SESSION))
end

Alors('les deux requêtes ont la même conversation et deux échanges distincts') do
  expect(@first['conversation']).to eq(USER_SESSION)
  expect(@second['conversation']).to eq(USER_SESSION)
  expect(@second['exchange']).not_to eq(@first['exchange'])
end

Alors('le portail reçoit tout de suite l\'identifiant de l\'échange') do
  expect(@response.status).to eq(202)

  @exchange_id = JSON.parse(@response.body)['exchange']
  expect(@exchange_id).to be_present
end

Alors('le portail reçoit le justificatif') do
  poll_until('le justificatif soit transmis') { @fake_requester.received_evidence.present? }
end

Alors('le portail reçoit le justificatif, sous {string}') do |format|
  poll_until('le justificatif soit transmis') { @fake_requester.received_evidence.present? }

  expect(@fake_requester.received_media_type).to eq(format)
end

Alors('le portail reçoit tout de suite un refus, de statut {string}') do |status|
  expect(@response.status).to eq(Integer(status))
end

# The provider produces the document as it answers and keeps no copy of it, so
# what a scenario can confront the received bytes with is the digest the journal
# recorded of them — which is exactly what chapter 4.8 has the data service log,
# and what `journal_des_echanges.md` offers for settling a dispute.
Alors('le justificatif reçu est celui que le journal des échanges a consigné') do
  expect(Digest::SHA256.hexdigest(@fake_requester.received_evidence.b))
    .to eq(journal.find_by!(event_type: 'response_sent').evidence_digest)
end

# Chapter 4.4 §4.3.2 names the two identifiers an exchange and a user session
# are correlated by. Asserted against what the `202` handed the portal, which is
# the only thing it has to correlate on — a delivery naming something else would
# be as unplaceable as one naming nothing.
Alors('le justificatif reçu porte l\'échange et la conversation que le 202 avait rendus') do
  expect(@fake_requester.received_delivery)
    .to eq('exchange' => @exchange_id, 'conversation' => JSON.parse(@response.body)['conversation'])
end

Alors('l\'échange passe à l\'état {string}') do |status|
  poll_until("l'échange porte l'état #{status}") { exchange_state['status'] == status }
end

# Chapter 4.5.2: the announcement is what sends the procedure portal back with a
# new Evidence Request « at the time of availability », so the date has to reach
# the caller and not merely the console.
Alors('le portail apprend la date à laquelle le justificatif sera disponible') do
  announced = exchange_state['responseAvailableAt']

  expect(announced).to be_present
  expect(Time.zone.parse(announced)).to be > Time.current
end

Alors('le portail ne reçoit aucun justificatif') do
  expect(@fake_requester.received_evidence).to be_nil
end

# The log is the only claim of these scenarios that cannot be read through the
# application: chapter 4.8 asks for a trace, and the trace is exposed by no
# route on purpose — it carries personal data.
Alors('le journal des échanges contient tout l\'échange, de l\'envoi de la requête à la remise du justificatif') do
  poll_until('le journal porte la remise') { journal.exists?(event_type: 'evidence_delivered') }

  # France answers itself over the single gateway of the example PMode, so one
  # exchange identifier carries both halves of it.
  expect(journal.pluck(:event_type)).to include(
    'request_sent', 'request_received', 'response_sent', 'response_received', 'evidence_delivered',
  )

  departure = journal.find_by!(event_type: 'request_sent')
  expect(departure.message_id).to be_present
  expect(departure.evidence_type_id).to eq(REQUESTED_EVIDENCE_TYPE)
  expect(departure.evidence_subject_key).to eq('dupont|sophie|1965-11-25')

  # The two halves must name the request identically, or nothing correlates a
  # response to the request that caused it.
  expect(journal.pluck(:request_id).compact.uniq).to contain_exactly(departure.request_id)

  delivery = journal.find_by!(event_type: 'evidence_delivered')
  expect(delivery.evidence_digest).to eq(Digest::SHA256.hexdigest(@fake_requester.received_evidence.b))
end

# Chapter 4.8 asks both its tables for « MIME type and full content of first
# MIME part ». The unit suite mocks the transport away, so only here can the
# bytes be shown to survive it — France answers itself over the single gateway
# of the example PMode, so what went out is what came back, and the two rows
# must hold the same document.
Alors('le journal des échanges contient le corps RegRep de chaque message, tel qu\'il a circulé') do
  sent = journal.where(event_type: AuditEvent::SENT_BY_FRANCE)
  carriers = journal.where(event_type: AuditEvent::SENT_BY_FRANCE + AuditEvent::RECEIVED_BY_FRANCE)

  expect(sent).not_to be_empty
  expect(carriers.count).to eq(sent.count * 2)
  expect(carriers.pluck(:regrep_mime_type).uniq).to contain_exactly('application/x-ebrs+xml')

  # Read by its root rather than matched on a prefix: only some of the templates
  # open on an XML declaration. `all(...)` is left alone too — in this world it
  # resolves to Capybara's finder, not the RSpec matcher.
  roots = carriers.pluck(:regrep_body).map { |body| Nokogiri::XML(body, &:strict).root.name }
  expect(roots.uniq - %w[QueryRequest QueryResponse]).to be_empty

  # France answers itself over the single gateway of the example PMode, so each
  # leg is journalled twice — once as it left, once as it came back. The two
  # rows must hold the same document, or the gateway altered what it carried.
  sent.find_each do |departure|
    arrival = journal.find_by!(event_type: departure.event_type.sub('_sent', '_received'))
    expect(arrival.regrep_body).to eq(departure.regrep_body)
  end
end

Alors('le journal des échanges contient la réponse différée du fournisseur') do
  poll_until("le journal porte l'annonce") { journal.exists?(event_type: 'response_received') }

  # A response did go out and did come back, and it carried no document: both
  # halves say so by the absence of a fingerprint.
  expect(journal.pluck(:event_type)).to include('request_sent', 'request_received', 'response_sent',
    'response_received')
  expect(journal.pluck(:evidence_digest).compact).to be_empty
end

# Exactly one error, and that one: a refusal that came after a preview request
# would also carry the `EDM:ERR:0002` that asked for it.
Alors('le journal des échanges contient la réception de l\'erreur {string}, et d\'aucune autre') do |code|
  poll_until("le journal porte la réception de #{code}") { journal.exists?(event_type: 'error_received') }

  expect(journal.where(event_type: 'error_received').pluck(:edm_error_code)).to eq([code])
end

def journal = ServerAuditEvent.where(exchange_id: @exchange_id)

# One user's session, named by the portal rather than left to the application:
# `R-EDM-ebMS-017` wants a UUID, and the same one twice is what makes the two
# requests one conversation.
USER_SESSION = '5fe50e16-d6b8-4005-b5ec-0ab097f34448'.freeze

# Chapter 3.2.3 makes the requirements of a procedure conjunctive and fixes no
# order among them: naming this one makes the type asked for the same on every
# run. docs/test_e2e.md records what the acceptance publishes under `00`.
REQUESTED_REQUIREMENT = 'https://sr.acc.oots.tech.ec.europa.eu/requirements/ffffffff-ffff-ffff-ffff-ffffffffffff'.freeze
REQUESTED_EVIDENCE_TYPE =
  'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/869a6748-bfc5-4de6-a0b4-ec0420f6b6a4'.freeze

def request_evidence(procedure, conversation: nil, preview: false, beneficiary: BENEFICIARY, format: nil, evidence_type: nil)
  Faraday.post("#{oots_france_url}/api/v1/evidence_requests", {
    procedureCode: procedure, countryCode: 'FR', conversationId: conversation, preview: preview,
    requirementId: (REQUESTED_REQUIREMENT if procedure == ProcedureCode::SYSTEM_CHECK),
    evidenceTypeId: evidence_type, format:,
  }.compact.to_json, contract_headers(beneficiary))
end

# A fresh token for each call, which the contract spends.
def contract_headers(beneficiary)
  token = @fake_requester.beneficiary_token(oots_france_url, beneficiary, requester_id: @requester_id)

  { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{token}" }
end

def state_of(response)
  expect(response.status).to eq(202)

  JSON.parse(response.body)
end

def exchange_state
  token = @fake_requester.call_token(oots_france_url, requester_id: @requester_id)
  JSON.parse(Faraday.get("#{oots_france_url}/api/v1/evidence_requests/#{@exchange_id}", nil,
    'Authorization' => "Bearer #{token}").body)
end

def oots_france_url = ENV.fetch('OOTS_FRANCE_URL')

# Where the fake requester listens: a name of the docker network, the evidence
# being delivered by the worker, which runs in another container.
FAKE_REQUESTER_URL = 'http://web:4000'.freeze

# The procedures the scenarios ask under.
FAKE_REQUESTER_PROCEDURES = [ProcedureCode::SYSTEM_CHECK, ProcedureCode::BIRTH_REGISTRATION,
                             ProcedureCode::STUDY_FINANCING].freeze
FAKE_REQUESTER_EXEMPTION = "Essai du système d'OOTS-France, sans usager".freeze

BENEFICIARY = { 'levelOfAssurance' => 'Substantial', 'familyName' => 'Dupont', 'givenName' => 'Sophie',
                'dateOfBirth' => '1965-11-25', 'placeOfBirth' => 'Nantes', 'gender' => 'female' }.freeze

# The student the API Particulier sandbox knows.
STUDENT = { 'levelOfAssurance' => 'Substantial', 'familyName' => 'Martin', 'givenName' => 'Jacques',
            'dateOfBirth' => '2004-01-01', 'placeOfBirth' => '75102', 'gender' => 'male' }.freeze

# The test identity `dk-substantial` of the fake FranceConnect+, whom France's
# preview space confirms when the user identifies again with it.
PREVIEWED_BENEFICIARY = { 'levelOfAssurance' => 'Substantial', 'familyName' => 'Sørensen', 'givenName' => 'Freja Marie',
                          'dateOfBirth' => '2001-04-17', 'placeOfBirth' => 'Aarhus', 'gender' => 'female' }.freeze

def poll_until(description)
  deadline = Time.current + MAX_WAIT

  loop do
    return if yield
    raise "Toujours pas vrai après #{MAX_WAIT} s : #{description}" if Time.current > deadline

    sleep POLL_INTERVAL
  end
end
