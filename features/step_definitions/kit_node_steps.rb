# The two example servers of the Node kit, started by `docker-compose.yml`
# under the `kit-node` profile in `web`'s network namespace: a name of the
# docker network, the evidence being delivered by the worker, which runs in
# another container.
KIT_NODE_SERVERS = {
  'avec le kit' => { url: 'http://web:4100', siret: '00000000000005' },
  'sans le kit' => { url: 'http://web:4200', siret: '00000000000006' },
}.freeze

# The example with the kit, started under the test service provider's
# identifier and key, which nobody registers.
KIT_NODE_TEST_REQUESTER = { url: 'http://web:4300' }.freeze

# What FranceConnect+ returns in its ID Token and UserInfo, which the portal
# hands the kit as it received it.
KIT_NODE_IDENTITY = { 'family_name' => 'Dupont', 'given_name' => 'Sophie', 'birthdate' => '1965-11-25',
                      'gender' => 'female', 'birthplace' => 'Nantes' }.freeze

# The test identities of the fake FranceConnect+ the preview space confirms,
# as FranceConnect+ would return them to the portal.
KIT_NODE_TEST_IDENTITIES = {
  'dk-substantial' => { 'family_name' => 'Sørensen', 'given_name' => 'Freja Marie', 'birthdate' => '2001-04-17',
                        'gender' => 'female', 'birthplace' => 'Aarhus' },
}.freeze

KIT_NODE_DELIVERIES = {
  'sans adresse de réception' => :withdrawn,
  'avec une adresse de réception qui refuse le justificatif' => :refused,
}.freeze

Étantdonné(
  /^un portail de démarche français bâti (avec le kit|sans le kit), inscrit comme fournisseur de service(?: (sans adresse de réception|avec une adresse de réception qui refuse le justificatif))?$/,
) do |server, delivery|
  @kit_server = KIT_NODE_SERVERS.fetch(server)
  poll_until("le serveur #{server} réponde") { kit_server_answers? }

  ServerRequesterRegistration.register(siret: @kit_server[:siret], url: @kit_server[:url],
    procedures: [ProcedureCode::SYSTEM_CHECK, ProcedureCode::BIRTH_REGISTRATION].index_with { FAKE_REQUESTER_EXEMPTION },
    delivery: KIT_NODE_DELIVERIES.fetch(delivery, :pushed))
end

Étantdonné(
  'un usager connecté sur ce portail sous une identité FranceConnect+ de niveau {string}, pour le dossier {string}',
) do |acr, reference|
  @kit_session = kit_sign_in(acr, reference)
end

Étantdonné(
  'un portail de démarche français bâti avec le kit, lancé avec l\'identifiant et la clé du fournisseur de service de test',
) do
  @kit_server = KIT_NODE_TEST_REQUESTER
  poll_until('le serveur lancé avec la clé de test réponde') { kit_server_answers? }
end

Étantdonné(
  'un usager connecté sur ce portail sous l\'identité de test {string} du faux FranceConnect+, pour le dossier {string}',
) do |key, reference|
  @kit_session = kit_sign_in('eidas2', reference, identity: KIT_NODE_TEST_IDENTITIES.fetch(key))
end

Quand(
  'le portail demande pour l\'usager un justificatif pour la démarche {string}, en acceptant que l\'usager le voie d\'abord',
) do |procedure|
  @response = kit_present(kit_seal({}, @kit_session), procedure, preview: true)
  expect(@response.status).to eq(202)
  @exchange_id = JSON.parse(@response.body)['exchange']
end

# What the request card does in the user's browser, under a fresh beneficiary
# token the portal generates.
Quand('le portail confirme la prévisualisation avec un nouveau jeton de l\'usager') do
  poll_until('l\'échange attende la prévisualisation') do
    JSON.parse(kit_get("/exchanges/#{@exchange_id}", @kit_session).body)['status'] == 'preview_required'
  end

  answer = Faraday.post("#{oots_france_url}/api/v1/evidence_requests/#{@exchange_id}/preview",
    { returnUrl: "#{@kit_server[:url]}/" }.to_json,
    'Content-Type' => 'application/json', 'Authorization' => "Bearer #{kit_seal({}, @kit_session)}")
  expect(answer.status).to eq(202)
  @confirmation = JSON.parse(answer.body)
end

Quand('le portail génère le jeton de l\'usager') do
  @beneficiary_token = kit_seal({}, @kit_session)
end

Quand('ce jeton est présenté à la France pour la démarche {string}') do |procedure|
  @response = kit_present(@beneficiary_token, procedure)
  @exchange_id = JSON.parse(@response.body)['exchange']
end

Étantdonné('un jeton de l\'usager présenté à la France pour la démarche {string}') do |procedure|
  @response = kit_present(kit_seal({}, @kit_session), procedure)
  expect(@response.status).to eq(202)
  @exchange_id = JSON.parse(@response.body)['exchange']
end

Quand('le portail génère un jeton pour l\'échange que la France a ouvert') do
  @call_token = kit_seal({ exchange: @exchange_id }, @kit_session)
end

Alors('la France accepte la demande') do
  expect(@response.status).to eq(202)
  expect(@exchange_id).to be_present
end

Alors('la France refuse le même jeton présenté une seconde fois, de code {string}') do |code|
  replay = kit_present(@beneficiary_token, ProcedureCode::SYSTEM_CHECK)

  expect(replay.status).to eq(401)
  expect(JSON.parse(replay.body)['code']).to eq(code)
end

Alors('le journal des échanges contient l\'usager tel que FranceConnect+ l\'a nommé') do
  poll_until('le journal porte la requête') { journal.exists?(event_type: 'request_sent') }

  expect(journal.find_by!(event_type: 'request_sent').evidence_subject_key).to eq('dupont|sophie|1965-11-25')
end

# Read from the server, as the portal filed it on the reference the
# `Oots-Signature` header names — not from a fake that would only prove a POST
# was made.
Alors('le portail reçoit le justificatif pour le dossier de l\'usager') do
  conversation = JSON.parse(@response.body)['conversation']

  poll_until('le justificatif soit envoyé au portail') do
    JSON.parse(kit_get('/case', @kit_session).body)
      .any? { |received| received['exchange'] == @exchange_id && received['conversation'] == conversation }
  end
end

Alors('le portail lit l\'état de l\'échange, qui contient la référence {string}') do |reference|
  answer = kit_get("/exchanges/#{@exchange_id}", @kit_session)

  expect(answer.status).to eq(200)
  expect(JSON.parse(answer.body)).to include('exchange' => @exchange_id, 'reference' => reference)
end

Alors('l\'état de l\'échange, lu par le portail, contient l\'instant avant lequel récupérer le justificatif') do
  poll_until('la France garde le justificatif') do
    JSON.parse(kit_get("/exchanges/#{@exchange_id}", @kit_session).body)['heldUntil'].present?
  end
end

# As the browser sends the form of the integration guide: `multipart/form-data`,
# the file field left empty. Net::HTTP builds it; Faraday 2 would need faraday-multipart.
Quand('l\'usager envoie son dossier au portail') do
  address = URI("#{@kit_server[:url]}/case")
  form = Net::HTTP::Post.new(address, 'Cookie' => @kit_session)
  form.set_form([['diploma', StringIO.new, { filename: '' }], ['oots_exchange', @exchange_id]], 'multipart/form-data')
  @submission = Net::HTTP.start(address.hostname, address.port) { it.request(form) }
end

Alors('le portail a récupéré le justificatif pour le dossier de l\'usager') do
  expect(@submission.code).to eq('200'), "#{@submission.code} : #{@submission.body}"
  expect(JSON.parse(@submission.body)).to include(include('exchange' => @exchange_id, 'format' => 'application/pdf'))
end

# The withdrawal erases nothing: the term is the one the evidence arrived with.
Alors('l\'état de l\'échange, lu par le portail, contient encore l\'instant avant lequel récupérer le justificatif') do
  state = JSON.parse(kit_get("/exchanges/#{@exchange_id}", @kit_session).body)

  expect(state).to include('status' => 'delivered', 'heldUntil' => be_present)
end

# Delivered to the reception address, the evidence is not withdrawn a second
# time, though France still holds it.
Alors('le dossier de l\'usager contient le justificatif une seule fois') do
  expect(@submission.code).to eq('200'), "#{@submission.code} : #{@submission.body}"
  expect(JSON.parse(@submission.body).count { |received| received['exchange'] == @exchange_id }).to eq(1)
end

# The token a card presents in the user's browser names its exchange, and
# opens that exchange's evidence.
Alors('la France répond le justificatif à qui présente le jeton que le portail génère pour cet échange') do
  narrowed = kit_seal({ exchange: @exchange_id }, @kit_session)
  answer = Faraday.get("#{oots_france_url}/api/v1/evidence_requests/#{@exchange_id}/document", nil,
    'Authorization' => "Bearer #{narrowed}")

  expect(answer.status).to eq(200)
  expect(answer.headers['Content-Type']).to start_with('application/pdf')
end

Alors('ce jeton contient l\'échange, et la France répond l\'état de cet échange à qui le présente') do
  expect(JWT.decode(@call_token, nil, false).first['exchange']).to eq(@exchange_id)

  answer = Faraday.get("#{oots_france_url}/api/v1/evidence_requests/#{@exchange_id}", nil, 'Authorization' => "Bearer #{@call_token}")
  expect(answer.status).to eq(200)
  expect(JSON.parse(answer.body)['exchange']).to eq(@exchange_id)
end

Alors(
  'le portail refuse de générer un jeton pour cet échange à la session d\'un autre dossier, de statut {string}',
) do |status|
  other = kit_sign_in('eidas2', 'DOSSIER-AUTRE')

  expect(kit_token_request({ exchange: @exchange_id }, other).status).to eq(Integer(status))
end

Alors('le portail refuse de générer un jeton pour cet échange sans session, de statut {string}') do |status|
  expect(kit_token_request({ exchange: @exchange_id }, nil).status).to eq(Integer(status))
end

def kit_server_answers?
  Faraday.get("#{@kit_server[:url]}/auth/public_keys").status == 200
rescue Faraday::ConnectionFailed
  false
end

# Stands for the return from FranceConnect+, which stays the portal's own.
def kit_sign_in(acr, reference, identity: KIT_NODE_IDENTITY)
  answer = Faraday.post("#{@kit_server[:url]}/login",
    { identity: identity.merge('acr' => acr), reference: }.to_json, 'Content-Type' => 'application/json')
  expect(answer.status).to eq(204)

  answer.headers['set-cookie'].split(';').first
end

def kit_token_request(body, cookie)
  Faraday.post("#{@kit_server[:url]}/oots/token", body.to_json,
    { 'Content-Type' => 'application/json', 'Cookie' => cookie }.compact)
end

def kit_seal(body, cookie)
  answer = kit_token_request(body, cookie)
  expect(answer.status).to eq(200)

  JSON.parse(answer.body).fetch('token')
end

def kit_get(path, cookie) = Faraday.get("#{@kit_server[:url]}#{path}", nil, 'Cookie' => cookie)

def kit_present(token, procedure, preview: false)
  Faraday.post("#{oots_france_url}/api/v1/evidence_requests", {
    procedureCode: procedure, countryCode: 'FR', preview:,
    requirementId: (REQUESTED_REQUIREMENT if procedure == ProcedureCode::SYSTEM_CHECK),
  }.compact.to_json, 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{token}")
end
