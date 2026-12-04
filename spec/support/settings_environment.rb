# The environment `Settings::Contract` is content with, built here rather than
# in one spec because two of them ask something to start on it: the contract
# itself, and the initializer that makes the worker read it.
module SettingsEnvironment
  # Those read as numbers need one, the others take anything non-blank. The two
  # timeouts are added rather than indexed — they leave REQUIRED to a deployment
  # that provides the dispositif — and all six intervals take the values of the
  # table of chapter 4.4.3: the contract refuses each pair equal, which one value
  # for every number would make them.
  def complete_environment
    Settings::REQUIRED
      .index_with { |name| name.in?(Settings::NUMERIC) ? '1000' : 'valeur' }
      .merge(france_connect_environment)
      .merge(outside_production)
      .merge(Settings::AGENT_DOMAINS => 'numerique.gouv.fr',
        'TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS' => 'urn:cef.eu:names:identifier:EAS:0009')
      .merge('DELAI_EXPIRATION_REQUETEUR_MINUTES' => '6', 'DELAI_EXPIRATION_FOURNISSEUR_MINUTES' => '5',
        'DELAI_REDIRECTION_REQUETEUR_MINUTES' => '15', 'DELAI_REDIRECTION_FOURNISSEUR_MINUTES' => '16',
        'DELAI_PREVISUALISATION_REQUETEUR_MINUTES' => '41', 'DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES' => '40')
      .merge('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => france_connect_key)
      .merge(Settings::SIGNING_KEYS.index_with { demo_signing_key })
      .merge(Settings::EVIDENCE_REQUESTERS => evidence_requesters)
  end

  # One requester by default; `urls` maps each SIRET to its `url`, where `nil`
  # leaves the member out.
  def evidence_requesters(urls = { '00000000000003' => 'http://web:3000/demo' })
    urls.transform_values { |url| { nom: 'Requêteur', url: }.compact }.to_json
  end

  # A FranceConnect+ declared at last: the contract refuses an environment that
  # declares none, and none of them is in REQUIRED — a deployment declares one,
  # the other or both. The fake alone, which is what a development machine and a
  # runner carry; the examples that are about the real one add its three.
  def france_connect_environment
    Settings::FRANCE_CONNECT.fetch('fake').each_value.index_with { 'valeur' }
  end

  # The directories of acceptance and the staging of API Particulier: what a
  # development machine, a runner and the acceptance server join, where the
  # contract lets the fake be declared.
  def outside_production
    { 'ENVIRONNEMENT_SERVICES_COMMUNS' => 'acc', 'URL_API_PARTICULIER' => Settings::API_PARTICULIER_STAGING }
  end

  # Every FranceConnect+ variable emptied, for the examples about a deployment
  # that declares none or half of one.
  def no_france_connect
    Settings::FRANCE_CONNECT.each_value.flat_map(&:values).index_with { '' }
  end

  # The fake emptied and the real one filled: what a deployment of production
  # declares, for the two scripts that judge one.
  def only_the_real_france_connect
    Settings::FRANCE_CONNECT.fetch('fake').each_value.index_with { '' }
      .merge('URL_VRAI_FRANCE_CONNECT' => 'https://auth.franceconnect.gouv.fr/api/v2',
        'IDENTIFIANT_CLIENT_VRAI_FRANCE_CONNECT' => 'identifiant-reel',
        'SECRET_CLIENT_VRAI_FRANCE_CONNECT' => 'secret-reel')
  end

  # Every ProConnect variable emptied: a deployment that declares none.
  def no_proconnect = Settings::PROCONNECT.each_value.index_with { '' }

  # The contract reads this one rather than merely finding it filled: it must
  # decode to a JWK, and declare an algorithm FranceConnect+ accepts.
  def france_connect_key(algorithm = 'RSA-OAEP-256')
    Base64.strict_encode64({ kty: 'RSA', alg: algorithm, use: 'enc' }.to_json)
  end

  # Read as well, and on another axis: it is the type and the curve that decide
  # here, ES256 being defined on P-256 alone.
  # A real P-256 key, drawn once: the contract builds it as a signature would.
  def demo_signing_key(kty: 'EC', crv: 'P-256', private: true)
    jwk = SettingsEnvironment.signing_jwk.merge('kty' => kty, 'crv' => crv, 'use' => 'sig').compact

    Base64.strict_encode64((private ? jwk : jwk.except('d')).to_json)
  end

  def self.signing_jwk
    @signing_jwk ||= JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')).export(include_private: true)
      .transform_keys(&:to_s)
  end

  def with_environment(variables)
    anciennes = variables.keys.index_with { |name| ENV.fetch(name, nil) }
    variables.each { |name, value| ENV[name] = value }
    yield
  ensure
    anciennes.each { |name, value| ENV[name] = value }
  end
end

RSpec.configure { |config| config.include(SettingsEnvironment) }
