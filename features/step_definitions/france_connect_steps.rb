DECLARED_CLAIMS = %w[sub given_name family_name birthdate gender birthplace person_identifier].freeze
ID_TOKEN_CLAIMS = %w[iss sub aud exp iat nonce acr].freeze

# The fake is a role of the suite: it is already running when the first step
# runs, and no step mounts it. What the scenario drives — a key rotation, a
# code aged past its lifetime — it drives over HTTP, from outside the process.
Étantdonné('un faux FranceConnect+ lancé à côté du scénario') do
  @issuer = ENV.fetch('FAKE_FRANCE_CONNECT_ISSUER')
  @france_connect = FakeFranceConnect.running ||
                    FakeFranceConnect::Runner.new(issuer: @issuer, procedure_url: procedure_url)

  expect(FakeFranceConnect::Runner.answering?(@issuer)).to be(true)
end

Étantdonné('un portail de test qui ne connaît de FranceConnect+ que son adresse de découverte') do
  @client = client_declared_as(FakeFranceConnect::Clients::PRIMARY_ID)
end

Quand('le portail lit le document de découverte') do
  @discovery = @client.discovery_response
end

Alors('le document contient l\'issuer du faux FranceConnect+ et ses cinq autres endpoints') do
  document = JSON.parse(@discovery.body)

  expect(document.fetch('issuer')).to eq(@issuer)

  # `all(...)` is Capybara's finder in this world, not the RSpec matcher.
  document.values_at('authorization_endpoint', 'token_endpoint', 'userinfo_endpoint', 'jwks_uri',
    'end_session_endpoint').each { |endpoint| expect(endpoint).to start_with(@issuer) }
end

Alors('le JWKS répond en {string} avec {string}') do |type, cache|
  key_set = @client.key_set_response

  expect(key_set.headers['Content-Type']).to include(type)
  expect(key_set.headers['Cache-Control']).to eq(cache)
end

Quand('le portail appelle \\/authorize') do
  @france_connect_response = @client.authorize
end

Quand('le portail appelle \\/authorize en POST') do
  @france_connect_response = @client.authorize(http_method: :post)
end

Quand('le portail appelle \\/authorize avec ces paramètres:') do |parameters|
  @france_connect_response = @client.authorize(**parameters.rows_hash.symbolize_keys.transform_values(&:presence))
end

Alors('la page de choix du pays s\'affiche') do
  expect(@france_connect_response.status).to eq(200)
  expect(@client.title).to eq('Choose your country')
end

Alors('le faux FranceConnect+ répond une page d\'erreur {int}') do |status|
  expect(@france_connect_response.status).to eq(status)
end

Alors('le navigateur n\'est pas redirigé') do
  expect(@france_connect_response.status).not_to eq(302)
end

Alors('le navigateur est redirigé vers la redirect_uri avec l\'erreur {string}') do |error|
  expect(@france_connect_response.status).to eq(302)
  expect(@france_connect_response.headers['Location']).to start_with(@client.redirect_uri)
  expect(@client.returned['error']).to eq(error)
end

Alors('l\'error_description est {string}') do |description|
  expect(@client.returned['error_description']).to eq(description)
end

Alors('la redirection contient le state de l\'appel et l\'iss du faux FranceConnect+, et aucun code') do
  expect(@client.returned).to include('state' => @client.state, 'iss' => @issuer)
  expect(@client.returned).not_to have_key('code')
end

Quand('l\'usager choisit le pays {string}') do |code|
  @france_connect_response = @client.choose_country(code)
end

Alors('la page des identités de test de ce pays s\'affiche') do
  expect(@france_connect_response.status).to eq(200)
  expect(@client.title).to eq('Choose a test identity')
end

Quand('l\'usager choisit l\'identité de test {string}') do |key|
  @france_connect_response = @client.choose_identity(key)
end

Quand('il saisit le prénom {string}, le nom {string} et la date de naissance {string}') do |given, family, born|
  @entered = { 'given_name' => given, 'family_name' => family, 'birthdate' => born }
  @france_connect_response = @client.enter_identity(@entered)
end

Quand(
  'il saisit le prénom {string}, le nom {string}, la date de naissance {string} et l\'identifiant eIDAS {string}',
) do |given, family, born, national_part|
  @entered = { 'given_name' => given, 'family_name' => family, 'birthdate' => born }
  @france_connect_response = @client.enter_identity(@entered.merge('national_part' => national_part))
end

Alors('le formulaire de saisie d\'une identité exige le prénom, le nom et la date de naissance') do
  expect(entered_identity_fields.values_at('given_name', 'family_name', 'birthdate')).to eq([true, true, true])
end

Alors('le formulaire de saisie d\'une identité n\'exige pas l\'identifiant eIDAS') do
  expect(entered_identity_fields.fetch('national_part')).to be(false)
end

Alors(
  'le formulaire de saisie d\'une identité affiche le prénom {string}, le nom {string}, ' \
  'la date de naissance {string} et l\'identifiant eIDAS {string}, modifiables',
) do |given, family, born, national_part|
  inputs = Nokogiri::HTML(@france_connect_response.body).css('form').last.css('input:not([type=hidden])')

  expect(inputs.to_h { |input| [input['name'], input['value']] }).to eq(
    'given_name' => given, 'family_name' => family, 'birthdate' => born, 'national_part' => national_part,
  )
  expect(inputs.select { |input| input.key?('readonly') || input.key?('disabled') }).to be_empty
end

# Each field of the form behind « Input an identity », and whether the page
# makes it required: a browser refuses to submit a required field left empty.
def entered_identity_fields
  form = Nokogiri::HTML(@france_connect_response.body).css('form').last

  form.css('input:not([type=hidden])').to_h { |input| [input['name'], input.key?('required')] }
end

Alors('la page de consentement affiche {string}') do |value|
  expect(@client.title).to eq('Authorise the transmission of your data')
  expect(@france_connect_response.body).to include(value)
end

Alors('la page d\'erreur contient {string}') do |error|
  expect(@france_connect_response.body).to include(error)
end

Alors('la page de consentement affiche l\'identité saisie') do
  expect(@client.title).to eq('Authorise the transmission of your data')
  expect(@france_connect_response.body).to include(*@entered.values)
end

Alors('le JWT déchiffré contient l\'identité saisie') do
  expect(@client.unseal(@userinfo.body)).to include(@entered)
end

Quand('l\'usager choisit un pays que le faux FranceConnect+ ne sert pas') do
  @france_connect_response = @client.choose_country('ZZ')
end

Quand('il choisit une identité que le faux FranceConnect+ ne connaît pas') do
  @france_connect_response = @client.choose_identity('personne')
end

Quand('il rejoue la dernière étape') do
  @france_connect_response = @client.resubmit('consent', 'yes')
end

Alors('la page de consentement liste les données transmises, en anglais') do
  expect(@client.title).to eq('Authorise the transmission of your data')
  expect(@france_connect_response.body).to include('will be transmitted', 'Freja Marie', 'Sørensen')
end

Quand('l\'usager consent à la transmission de ses données') do
  @france_connect_response = @client.confirm
  @returned = @client.returned
end

Alors('le navigateur est redirigé vers la redirect_uri avec un code et le state de l\'appel') do
  expect(@france_connect_response.status).to eq(302)
  expect(@france_connect_response.headers['Location']).to start_with(@client.redirect_uri)
  expect(@client.returned).to include('state' => @client.state)
  expect(@client.returned['code']).to be_present
end

Quand('l\'usager s\'identifie avec l\'identité de test {string} au niveau demandé {string}') do |key, acr|
  @returned = identify(@client, key, acr_values: acr)
end

Quand('l\'usager s\'identifie avec l\'identité de test {string} au niveau demandé {string}, en réclamant amr') do |key, acr|
  @returned = identify(@client, key, acr_values: acr, claims: '{"id_token":{"amr":{"essential":true}}}')
end

Quand('l\'usager s\'identifie avec l\'identité de test {string} au niveau demandé {string}, avec le scope profile') do |key, acr|
  @returned = identify(@client, key, acr_values: acr, scope: "#{FranceConnectServiceProvider::DEFAULT_SCOPE} profile")
end

Quand('le portail échange le code contre les jetons') do
  @exchange = @client.exchange(@returned.fetch('code'))
  @tokens = JSON.parse(@exchange.body) if @exchange.status == 200
end

Alors('la réponse contient un access_token, le type {string}, une durée de {int} secondes et un id_token') do |type, expiry|
  expect(@exchange.status).to eq(200)
  expect(@tokens).to include('token_type' => type, 'expires_in' => expiry)
  expect(@tokens['access_token']).to be_present
  expect(@tokens['id_token']).to be_present
end

Quand('le portail rejoue le même code') do
  @exchange = @client.exchange(@returned.fetch('code'))
end

Quand('le portail échange le code avec un mauvais secret') do
  @exchange = @client.exchange(@returned.fetch('code'), client_secret: 'ce-n-est-pas-le-secret')
end

Quand('le portail échange le code en annonçant un autre grant_type') do
  @exchange = @client.exchange(@returned.fetch('code'), grant_type: 'password')
end

Quand('le portail échange le code en annonçant une autre redirect_uri') do
  @exchange = @client.exchange(@returned.fetch('code'), redirect_uri: 'https://ailleurs.invalid/retour')
end

Quand('un second portail échange ce code') do
  @exchange = client_declared_as(FakeFranceConnect::Clients::SECONDARY_ID).exchange(@returned.fetch('code'))
end

Quand('le faux FranceConnect+ vieillit le code d\'autorisation de {int} secondes') do |seconds|
  @france_connect.age_authorization_codes(seconds)
end

Quand('le faux FranceConnect+ vieillit le jeton d\'accès de {int} secondes') do |seconds|
  @france_connect.age_access_tokens(seconds)
end

Quand('le portail présente son secret en {string} seulement') do |_scheme|
  @exchange = @client.exchange_with_basic_authentication(@returned.fetch('code'))
end

Alors('\\/token refuse la demande') do
  expect(@exchange.status).to be >= 400
end

Alors('l\'ID Token contient {string} égal à {string}') do |claim, value|
  expect(@client.unseal(@tokens.fetch('id_token'))[claim]).to eq(value)
end

Alors('l\'ID Token contient {string} égal à {string} seul') do |claim, value|
  expect(@client.unseal(@tokens.fetch('id_token'))[claim]).to eq([value])
end

# Only the procedure's private key opens it: another key of the same type does
# not, and the JWE is therefore addressed to it and to nobody else.
Alors('seule la clé privée du portail déchiffre l\'id_token') do
  expect(@client.decrypted(@tokens.fetch('id_token'))).to be_present
  expect { JWE.decrypt(@tokens.fetch('id_token'), OpenSSL::PKey::RSA.generate(2048)) }
    .to raise_error(StandardError)
end

Alors('le JWT déchiffré est signé par une clé du JWKS du faux FranceConnect+') do
  expect(@client.unseal(@tokens.fetch('id_token'))).to be_a(Hash)
end

Alors('le JWT déchiffré contient iss, sub, aud, exp, iat, nonce et acr') do
  claims = @client.unseal(@tokens.fetch('id_token'))

  expect(claims.keys).to include(*ID_TOKEN_CLAIMS)
  expect(claims).to include('iss' => @issuer, 'aud' => @client.client_id)
  expect(claims.fetch('exp') - claims.fetch('iat')).to eq(60)
end

Alors('le JWT déchiffré ne contient pas {string}') do |claim|
  expect(@client.unseal(@tokens.fetch('id_token'))).not_to have_key(claim)
end

Quand(%r{^(?:le portail|il) appelle /userinfo$}) do
  @userinfo = @client.userinfo(@tokens.fetch('access_token'))
end

Quand('le portail appelle \\/userinfo avec un jeton d\'accès inconnu') do
  @userinfo = @client.userinfo(SecureRandom.hex(32))
end

Alors('\\/userinfo refuse la demande') do
  expect(@userinfo.status).to eq(401)
end

Alors('la réponse est en {string}') do |type|
  expect(@userinfo.headers['Content-Type']).to include(type)
end

Alors('\\/userinfo contient {string} égal à {string}') do |claim, value|
  expect(@client.unseal(@userinfo.body)[claim]).to eq(value)
end

Alors('\\/userinfo ne contient pas {string}') do |claim|
  expect(@client.unseal(@userinfo.body)).not_to have_key(claim)
end

Alors('le sub de \\/userinfo fait 64 caractères hexadécimaux suivis de {string}, sans contenir {string}') do |suffix, part|
  subject = @client.unseal(@userinfo.body).fetch('sub')

  expect(subject).to match(/\A\h{64}#{suffix}\z/)
  expect(subject).not_to include(part)
end

Alors(
  'le JWT déchiffré contient exactement sub, given_name, family_name, birthdate, gender, birthplace et person_identifier',
) do
  expect(@client.unseal(@userinfo.body).keys).to contain_exactly(*DECLARED_CLAIMS)
end

Alors('le JWT déchiffré contient en plus {string}, égal au {string}') do |added, mirrored|
  claims = @client.unseal(@userinfo.body)

  expect(claims.keys).to contain_exactly(*DECLARED_CLAIMS, added)
  expect(claims.fetch(added)).to eq(claims.fetch(mirrored))
end

Quand('l\'usager s\'identifie deux fois avec l\'identité de test {string}') do |key|
  @subjects = Array.new(2) { subject_of(@client, key) }
end

Alors('les deux sub sont égaux, de {int} caractères hexadécimaux suivis de {string}') do |length, suffix|
  expect(@subjects.uniq.size).to eq(1)
  expect(@subjects.first).to match(/\A\h{#{length}}#{suffix}\z/)
end

Alors('les deux sub ne ressemblent à aucun identifiant eIDAS') do
  expect(@subjects.first).not_to include('/')
end

Quand('l\'usager s\'identifie avec l\'identité de test {string} auprès d\'un second portail') do |key|
  @other_subject = subject_of(client_declared_as(FakeFranceConnect::Clients::SECONDARY_ID), key)
end

Alors('le sub obtenu par le second portail diffère de celui du premier') do
  expect(@other_subject).not_to eq(@subjects.first)
end

Quand('le portail lit le JWKS') do
  @key_set_before = @client.published_kids
end

Quand('le faux FranceConnect+ change de clé de signature') do
  @france_connect.rotate_signing_key
  @rotated_france_connect = @france_connect
end

Alors('le kid du jeton est absent du JWKS lu avant la rotation') do
  @kid = @client.signing_kid(@tokens.fetch('id_token'))

  expect(@key_set_before).not_to include(@kid)
end

Alors('le kid du jeton est présent dans le JWKS relu après la rotation, et la signature s\'y vérifie') do
  expect(@client.published_kids).to include(@kid)
  expect(@client.unseal(@tokens.fetch('id_token'))).to include('sub')
end

Quand('le portail déconnecte l\'usager vers l\'adresse déclarée') do
  @logout_state = SecureRandom.hex(8)
  @france_connect_response = @client.end_session('id_token_hint' => hint, 'state' => @logout_state,
    'post_logout_redirect_uri' => declared_logout_url)
end

Alors('le navigateur est redirigé vers cette adresse avec son state') do
  expect(@france_connect_response.status).to eq(302)
  expect(@france_connect_response.headers['Location']).to start_with(declared_logout_url)
  expect(URI.decode_www_form(URI.parse(@france_connect_response.headers['Location']).query).to_h)
    .to include('state' => @logout_state)
end

Alors('le faux FranceConnect+ affiche sa page de déconnexion, sans rediriger') do
  expect(@france_connect_response.status).to eq(200)
  expect(@france_connect_response.body).to include('You are signed out')
end

Quand('le portail déconnecte l\'usager vers une adresse non déclarée') do
  @france_connect_response = @client.end_session('id_token_hint' => hint,
    'post_logout_redirect_uri' => 'https://ailleurs.invalid/parti')
end

Quand('le portail déconnecte l\'usager avec un paramètre inconnu') do
  @france_connect_response = @client.end_session('id_token_hint' => hint, 'fantaisie' => 'oui')
end

Quand('le portail déconnecte l\'usager avec un id_token_hint illisible') do
  @france_connect_response = @client.end_session('id_token_hint' => 'ceci.nest.pas.un.jwt')
end

Quand('le portail déconnecte l\'usager sans id_token_hint') do
  @france_connect_response = @client.end_session({})
end

def procedure_url = ENV.fetch('OOTS_FRANCE_URL')

def declared_logout_url = "#{procedure_url}/demo/franceconnect/retour_deconnexion"

def hint = @client.decrypted(@tokens.fetch('id_token'))

def client_declared_as(client_id)
  FranceConnectServiceProvider.new(
    issuer: ENV.fetch('FAKE_FRANCE_CONNECT_ISSUER'), client_id: client_id,
    client_secret: FakeFranceConnect::Clients::SECRETS.fetch(client_id),
    redirect_uri: "#{procedure_url}/demo/franceconnect/retour_connexion",
    private_key_jwk: Settings.france_connect_private_key_jwk,
  )
end

# The three pages, walked as a browser walks them: the country, an identity of
# that country, the consent.
def identify(client, key, **overrides)
  client.authorize(**overrides)
  client.choose_country('DK')
  client.choose_identity(key)
  client.confirm

  client.returned
end

def subject_of(client, key)
  returned = identify(client, key)
  tokens = JSON.parse(client.exchange(returned.fetch('code')).body)

  client.unseal(tokens.fetch('id_token')).fetch('sub')
end
