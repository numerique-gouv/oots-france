# The token a registered service provider sends, sealed as `BeneficiaryToken`
# expects it: signed with the requester's key, encrypted for ours. The two keys
# are this module's, and `stub_token_keys` makes this deployment read them —
# ours from `Settings`, the requester's from whatever key set it fetches.
module RequesterTokens
  def requester_signing_key = @requester_signing_key ||= OpenSSL::PKey::EC.generate('prime256v1')

  def our_decryption_key = @our_decryption_key ||= OpenSSL::PKey::RSA.generate(2048)

  def stub_token_keys
    allow(Settings).to receive(:private_key_jwk)
      .and_return(JWT::JWK.new(our_decryption_key).export(include_private: true).transform_keys(&:to_s))
    allow(JwksFetcher).to receive(:new).and_return(requester_key_fetcher)
  end

  def requester_key_fetcher
    @requester_key_fetcher ||= instance_double(JwksFetcher, call: JWT::JWK::Set.new([JWT::JWK.new(requester_signing_key).export]))
  end

  def beneficiary_claims
    { 'levelOfAssurance' => 'Substantial', 'familyName' => 'Dupont', 'givenName' => 'Sophie', 'dateOfBirth' => '1965-11-25' }
  end

  # The four claims of the contract, each overridable — `nil` removes one.
  def contract_claims(iss: '00000000000002', **overrides)
    { 'iss' => iss, 'aud' => Settings.oots_france_url, 'exp' => 4.minutes.from_now.to_i, 'jti' => SecureRandom.uuid }
      .merge(beneficiary_claims).merge(overrides.transform_keys(&:to_s)).compact
  end

  def requester_token(signing_key: requester_signing_key, kid: JWT::JWK.new(signing_key).export[:kid], **)
    signed = JWT.encode(contract_claims(**), signing_key, 'ES256', kid:)

    JWE.encrypt(signed, our_decryption_key.public_key, alg: 'RSA-OAEP-256', enc: 'A256GCM')
  end

  # The call token `CallToken` opens: signed, not encrypted, its three claims
  # each overridable — `nil` removes one — and `exchange` added when named.
  def call_token(signing_key: requester_signing_key, iss: '00000000000002', kid: JWT::JWK.new(signing_key).export[:kid],
                 **overrides)
    claims = { 'iss' => iss, 'aud' => Settings.oots_france_url, 'exp' => 4.minutes.from_now.to_i }
      .merge(overrides.transform_keys(&:to_s)).compact

    JWT.encode(claims, signing_key, 'ES256', kid:)
  end

  # What a developer's server signs with the published key, under the `kid` the
  # kit gives it: the RFC 7638 thumbprint.
  def test_requester_signing
    { signing_key: JWT::JWK.new(TestRequester::SIGNING_KEY).signing_key,
      kid: TestRequester.key_set[:keys].sole['kid'], iss: TestRequester::ID }
  end

  # The requester `call_token` names by default, registered with the key it
  # signs with — the requester of the factory's exchanges.
  def register_reader
    stub_token_keys
    RequesterRegistration.register!(siret: '00000000000002', name: 'Mairie de test', jwks_url: 'https://mairie.example/cles',
      delivery_url: 'https://mairie.example/reception', procedures: { '00' => nil })
  end

  def bearer(token) = { 'Authorization' => "Bearer #{token}" }
end
