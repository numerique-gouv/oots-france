module Settings
  REQUIRED = %w[
    FRENCH_PROVIDER_ID
    FRENCH_PROVIDER_ID_SCHEME
    FRENCH_PROVIDER_NAME
    OOTS_FRANCE_URL
    PRIVATE_KEY_JWK_BASE64
    DELIVERY_SIGNING_KEY_JWK_BASE64
    FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64
    DEMO_SIGNING_KEY_JWK_BASE64
    DOMIBUS_BASE_URL
    DOMIBUS_PASSWORD
    DOMIBUS_SENDER_ID
    GATEWAY_NOTIFICATION_PASSWORD
    COMMON_SERVICES_ENVIRONMENT
    AUDIT_TRAIL_PRIMARY_KEY
    AUDIT_TRAIL_DETERMINISTIC_KEY
    AUDIT_TRAIL_KEY_DERIVATION_SALT
    API_PARTICULIER_URL
    API_PARTICULIER_TOKEN
  ].freeze

  # Keeps the requesting side shut until the system is homologated — a decision
  # of this deployment, which no chapter names.
  EVIDENCE_REQUEST_SWITCH = 'EVIDENCE_REQUEST_ENABLED'.freeze

  # The only two key management algorithms FranceConnect+ encrypts an ID Token
  # and a UserInfo response with, each paired with `A256GCM`. `Settings::Contract`
  # refuses any other at startup: published outside these two, the key fails
  # during a live exchange instead — with a user already midway through an
  # authentication, and far from anything this deployment can read.
  # https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-chiffrement-signature-fcplus/
  FRANCE_CONNECT_KEY_ALGORITHMS = %w[ECDH-ES RSA-OAEP-256].freeze

  # The only key type ES256 can use, ES256 being defined on P-256 alone
  # (RFC 7518 §3.4).
  SIGNING_CURVE = %w[EC P-256].freeze

  SIGNING_KEYS = %w[DELIVERY_SIGNING_KEY_JWK_BASE64 DEMO_SIGNING_KEY_JWK_BASE64].freeze

  APPLICATION_DATABASE_ROLE = {
    username: 'APPLICATION_DATABASE_USERNAME',
    password: 'APPLICATION_DATABASE_PASSWORD',
  }.freeze

  FRANCE_CONNECT = {
    'real' => { issuer: 'REAL_FRANCE_CONNECT_ISSUER',
                client_id: 'REAL_FRANCE_CONNECT_CLIENT_ID',
                client_secret: 'REAL_FRANCE_CONNECT_CLIENT_SECRET' },
    FranceConnectInstance::FAKE => { issuer: 'FAKE_FRANCE_CONNECT_ISSUER' },
  }.freeze

  FAKE_FRANCE_CONNECT_CREDENTIALS = {
    client_id: FranceConnectInstance::FAKE_CLIENT_ID,
    client_secret: FranceConnectInstance::FAKE_CLIENT_SECRET,
  }.freeze

  # The staging of API Particulier: a deployment joining any other reads real
  # people's data, which is what `Settings.production?` calls production.
  # `scripts/check_secrets.sh` and `scripts/setup_server.sh`, judging the same,
  # read it in `.env.oots.template` instead.
  API_PARTICULIER_STAGING = 'https://staging.particulier.api.gouv.fr'.freeze

  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/implementation_technique
  PROCONNECT = {
    issuer: 'PROCONNECT_ISSUER',
    client_id: 'PROCONNECT_CLIENT_ID',
    client_secret: 'PROCONNECT_CLIENT_SECRET',
  }.freeze

  # ProConnect filters nothing on a service provider's behalf: « c'est à vous de
  # vérifier si l'utilisateur authentifié a le droit d'accéder à votre service ».
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/restriction_acces
  AGENT_DOMAINS = 'PROCONNECT_AGENT_DOMAINS'.freeze

  # The docker service name the gateway notifies under, a host and not a
  # variable: scripts/configure_domibus.sh composes its `NOTIFICATION_URL` so.
  GATEWAY_NOTIFICATION_HOST = 'web'.freeze

  COMMON_SERVICES_BASE_URLS = {
    'eb' => 'EVIDENCE_BROKER_BASE_URL',
    'dsd' => 'DATA_SERVICE_DIRECTORY_BASE_URL',
  }.freeze

  class << self
    def verify! = Contract.new.verify!

    def evidence_request_enabled? = evidence_request_switch == 'true'

    # A deployment of production is recognised by the directories it joins, or
    # by an API Particulier other than its staging: where they answer about
    # real people. `docs/deploiement.md` publishes the same criterion.
    def production? = production_markers.any?

    # The variables that make it so, for a refusal to name.
    def production_markers
      { 'COMMON_SERVICES_ENVIRONMENT' => production_directories?,
        'API_PARTICULIER_URL' => real_api_particulier? }.select { |_name, production| production }.keys
    end

    def french_provider_identity
      {
        id: required('FRENCH_PROVIDER_ID'), type_id: required('FRENCH_PROVIDER_ID_SCHEME'),
        name: required('FRENCH_PROVIDER_NAME'),
      }
    end

    def api_particulier_url = required('API_PARTICULIER_URL').delete_suffix('/')

    def api_particulier_token = required('API_PARTICULIER_TOKEN')

    # Read here and never from the request: the FranceConnect+ portal refuses a
    # `redirect_uri` it was not given, so one derived from a `Host` header would
    # fail on the header an attacker sets, and only there.
    def oots_france_url = required('OOTS_FRANCE_URL').delete_suffix('/')

    def without_tls? = oots_france_url.downcase.start_with?('http:')

    def france_connect_instances = FRANCE_CONNECT.keys.filter_map { |name| france_connect_instance(name) }

    def preview_france_connect_instance
      france_connect_instance('real') || france_connect_instance(FranceConnectInstance::FAKE)
    end

    def france_connect_instance(name)
      variables = FRANCE_CONNECT[name]
      return nil if variables.nil?

      values = variables.transform_values { |variable| optional(variable) }
      return nil if values.each_value.any?(&:nil?)

      values = values.merge(FAKE_FRANCE_CONNECT_CREDENTIALS) if name == FranceConnectInstance::FAKE
      FranceConnectInstance.new(name:, **values)
    end

    def proconnect_instance
      values = PROCONNECT.transform_values { |variable| proconnect_value(variable) }
      return nil if values.each_value.any?(&:nil?)

      ProConnectInstance.new(**values)
    end

    # Read in `development` alone — in `test`, in continuous integration and in
    # production only the environment counts, whatever key the process holds.
    # Without the key the file reads as empty.
    # https://guides.rubyonrails.org/security.html#custom-credentials
    def proconnect_value(name)
      optional(name) || (Rails.application.credentials.dig(:proconnect, PROCONNECT.key(name)).presence if Rails.env.development?)
    end

    # Read at every request of the console and not once: a domain taken out of
    # the list closes the sessions it had opened at their next page.
    def proconnect_agent_domains
      ENV.fetch(AGENT_DOMAINS, '').split(',').map { |domain| domain.strip.downcase }.reject(&:empty?)
    end

    def private_key_jwk = decode_jwk('PRIVATE_KEY_JWK_BASE64')

    def delivery_signing_key_jwk = decode_jwk('DELIVERY_SIGNING_KEY_JWK_BASE64')

    # Distinct from `private_key_jwk`, and not by accident: two interfaces, two
    # correspondents, two keys.
    def france_connect_private_key_jwk = decode_jwk('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64')

    def demo_signing_key_jwk = decode_jwk('DEMO_SIGNING_KEY_JWK_BASE64')

    def permitted_host?(host)
      permitted_hosts.include?(host.to_s.sub(/:\d+\z/, '').downcase)
    end

    # `acc` or `prod`: the segment of the NAPTR name chapter 3.4 publishes.
    def common_services_environment = required('COMMON_SERVICES_ENVIRONMENT')

    # Chapter 3.4 publishes the address of an instance as a NAPTR record, which
    # a deployment answering elsewhere — a caching proxy — has no way of being
    # named by. Set, this address is that instance; left empty, the record
    # decides, which is what every configuration here does.
    def common_services_base_url(service) = ENV.fetch(COMMON_SERVICES_BASE_URLS.fetch(service), nil).presence

    # Read without raising, unlike everything else here: this one is read while
    # the framework boots, and `rails db:test:prepare` or the task that renders
    # the specimen messages boot it without ever touching the log.
    def audit_trail_encryption
      {
        primary_key: optional('AUDIT_TRAIL_PRIMARY_KEY'),
        deterministic_key: optional('AUDIT_TRAIL_DETERMINISTIC_KEY'),
        key_derivation_salt: optional('AUDIT_TRAIL_KEY_DERIVATION_SALT'),
      }
    end

    # Both or neither: one alone is a typo or a secret lost in a rotation, so the
    # second read is `required` — answering `nil` would disarm the engine-level
    # guarantee on the exchange log without a word.
    def application_database_role
      return nil if APPLICATION_DATABASE_ROLE.each_value.none? { |name| optional(name) }

      APPLICATION_DATABASE_ROLE.transform_values { |name| required(name) }
    end

    def domibus_base_url = required('DOMIBUS_BASE_URL')

    def domibus_password = required('DOMIBUS_PASSWORD')

    # The password Domibus puts on the calls it makes *to us*, configured on the
    # gateway under `wsplugin.push.auth.password`.
    def gateway_notification_password = required('GATEWAY_NOTIFICATION_PASSWORD')

    def domibus_sender_id = required('DOMIBUS_SENDER_ID')

    # The Common Services LCM access point, as the PMode loaded writes it:
    # « CS-LCM-AP » in chapter 3.6.3 §3.6, and one party for the UAT and another
    # for acceptance.
    def lcm_party = required('LCM_PARTY')

    # The `originalSender` of a submission, « the identifier of the competent
    # Member State authority », under one of the two schemes §3.6 admits.
    def lcm_authority
      name = 'LCM_AUTHORITY_ID_SCHEME'
      scheme = required(name)
      raise ConfigurationError, I18n.t('lib.settings.lcm_authority_scheme', name:, value: scheme) unless IdentifierScheme.agent_scheme?(scheme)

      { id: required('LCM_AUTHORITY_ID'), type_id: scheme }
    end

    private

    # Case ignored: a DNS name is, so `PROD` resolves the directories of
    # production as surely as `prod`.
    def production_directories? = ENV.fetch('COMMON_SERVICES_ENVIRONMENT', '').strip.casecmp?('prod')

    def real_api_particulier? = ENV.fetch('API_PARTICULIER_URL', '').strip.delete_suffix('/') != API_PARTICULIER_STAGING

    def decode_jwk(name) = JSON.parse(Base64.decode64(required(name)))

    def permitted_hosts = [URI(oots_france_url).host&.downcase, GATEWAY_NOTIFICATION_HOST].compact

    def evidence_request_switch = boolean_switch(EVIDENCE_REQUEST_SWITCH)

    # The value is compared unstripped on purpose: a caller compares it to one
    # of the two words, so a padded value reads as the other answer, and
    # accepting it here would apply the opposite of what the deployment wrote.
    def boolean_switch(name)
      value = optional(name)
      return value if value.nil? || value.in?(%w[true false])

      raise ConfigurationError,
        I18n.t('lib.settings.not_boolean', name:, value:)
    end

    def optional(name) = ENV.fetch(name, nil).presence

    def required(name)
      value = ENV.fetch(name, nil)
      return value if present?(value)

      raise ConfigurationError,
        I18n.t('lib.settings.required', name:)
    end

    def present?(value) = value.is_a?(String) && !value.strip.empty?
  end
end
