# Single door onto the environment.
#
# One door and not several, because a variable read at its point of use is a
# variable nobody validates: an absent decryption key surfaces mid-request as a
# deserialisation error, an absent password fails the first call to the
# gateway, and a URL captured when a file loads freezes for the life of the process.
# `verify!` fails at startup instead, on the whole of REQUIRED at once.
module Settings
  # Absent or blank, these leave the application unable to answer anything.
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

  # What keeps the requesting side shut until the system is homologated — a
  # decision of this deployment, which no chapter names: left empty it stays
  # shut, and only `true` opens it.
  EVIDENCE_REQUEST_SWITCH = 'EVIDENCE_REQUEST_ENABLED'.freeze

  # The only two key management algorithms FranceConnect+ encrypts an ID Token
  # and a UserInfo response with, each paired with `A256GCM`. `Settings::Contract`
  # refuses any other at startup: published outside these two, the key fails
  # during a live exchange instead — with a user already midway through an
  # authentication, and far from anything this deployment can read.
  # https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-chiffrement-signature-fcplus/
  FRANCE_CONNECT_KEY_ALGORITHMS = %w[ECDH-ES RSA-OAEP-256].freeze

  # The only key type ES256 can use — the algorithm of `BeneficiaryToken::SIGNATURE`,
  # which `DeliverySignature` signs with too —, ES256 being defined on P-256
  # alone (RFC 7518 §3.4).
  # `Settings::Contract` refuses any other at startup, for the reason it refuses
  # a FranceConnect+ key of the wrong algorithm.
  SIGNING_CURVE = %w[EC P-256].freeze

  # The two keys this deployment signs with, each held to `SIGNING_CURVE`: the
  # delivery of the evidence to a service provider, and the beneficiary token
  # the demonstration procedure emits.
  SIGNING_KEYS = %w[DELIVERY_SIGNING_KEY_JWK_BASE64 DEMO_SIGNING_KEY_JWK_BASE64].freeze

  # The restricted role `web` and `worker` connect with. Optional, but paired.
  APPLICATION_DATABASE_ROLE = {
    username: 'APPLICATION_DATABASE_USERNAME',
    password: 'APPLICATION_DATABASE_PASSWORD',
  }.freeze

  # The FranceConnect+ a deployment may declare, in the order the home page of
  # the demonstration offers them: the real one by its issuer and the two
  # credentials the portal delivered, the fake by its address alone — its
  # credentials are `FranceConnectInstance::FAKE_CLIENT_ID` and
  # `FAKE_CLIENT_SECRET`, which no deployment chooses. Outside REQUIRED because a
  # deployment declares one, the other or both: what is mandatory is that at
  # least one be complete, and a declaration begun be finished, which
  # `Settings::Contract` is what refuses.
  #
  # The names say which of the two they declare, so that editing the file cannot
  # fill half of one with half of the other.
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

  # The staging of API Particulier, the address `.env.oots.template` gives
  # `API_PARTICULIER_URL`: a deployment joining any other reads real people's
  # data, which is what `Settings::Contract` calls production. The two scripts
  # judging the same, `scripts/check_secrets.sh` and `scripts/setup_server.sh`,
  # read it in the template instead.
  API_PARTICULIER_STAGING = 'https://staging.particulier.api.gouv.fr'.freeze

  # The ProConnect the administration space opens through: an issuer and the
  # two credentials it knows this console by. Outside REQUIRED, because a
  # deployment that declares none still answers the exchanges it exists for —
  # only its console stays shut — and `Settings::Contract` refuses a
  # declaration begun and left unfinished.
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/implementation_technique
  PROCONNECT = {
    issuer: 'PROCONNECT_ISSUER',
    client_id: 'PROCONNECT_CLIENT_ID',
    client_secret: 'PROCONNECT_CLIENT_SECRET',
  }.freeze

  # The email domains whose agents the console admits, separated by commas.
  # ProConnect filters nothing on a service provider's behalf: « c'est à vous de
  # vérifier si l'utilisateur authentifié a le droit d'accéder à votre service ».
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/restriction_acces
  AGENT_DOMAINS = 'PROCONNECT_AGENT_DOMAINS'.freeze

  # The docker service name the gateway notifies under, a host and not a
  # variable: scripts/configure_domibus.sh composes its `NOTIFICATION_URL` so.
  GATEWAY_NOTIFICATION_HOST = 'web'.freeze

  # Optional, one per Common Service, keyed by the name `CommonServicesInstance` uses.
  COMMON_SERVICES_BASE_URLS = {
    'eb' => 'EVIDENCE_BROKER_BASE_URL',
    'dsd' => 'DATA_SERVICE_DIRECTORY_BASE_URL',
  }.freeze

  class << self
    def verify! = Contract.new.verify!

    def evidence_request_enabled? = evidence_request_switch == 'true'

    def french_provider_identity
      {
        id: required('FRENCH_PROVIDER_ID'), type_id: required('FRENCH_PROVIDER_ID_SCHEME'),
        name: required('FRENCH_PROVIDER_NAME'),
      }
    end

    # API Particulier, which France reads the student status from: where it
    # answers, and the token — the staging's public one, or the one DataPass
    # delivered for another address.
    def api_particulier_url = required('API_PARTICULIER_URL').delete_suffix('/')

    def api_particulier_token = required('API_PARTICULIER_TOKEN')

    # Where this deployment answers, and the origin the three addresses declared
    # to FranceConnect+ are built on. Read here and never from the request: the
    # portal refuses a `redirect_uri` it was not given, so one derived from a
    # `Host` header would fail on the header an attacker sets, and only there.
    def oots_france_url = required('OOTS_FRANCE_URL').delete_suffix('/')

    # The local loop and continuous integration, whose stack serves itself and
    # its fake requester in `http://`: there, what a correspondent declares in
    # `http://` and on a host of the stack is admitted.
    def without_tls? = oots_france_url.downcase.start_with?('http:')

    # The FranceConnect+ this deployment declares, in the order `FRANCE_CONNECT`
    # writes them: what the home page of the demonstration offers a card for.
    def france_connect_instances = FRANCE_CONNECT.keys.filter_map { |name| france_connect_instance(name) }

    # The one France's preview space sends a user to by default, offering no
    # choice: the real FranceConnect+ wherever it is declared, the fake
    # otherwise — the fake being what the suite and a development machine
    # play. `PreviewFranceConnect` chooses the fake for one kind of request.
    def preview_france_connect_instance
      france_connect_instance('real') || france_connect_instance(FranceConnectInstance::FAKE)
    end

    # One of them by name, or `nil` for a name this deployment does not declare
    # — which is what the submission of the home page is checked against, and
    # what a session written when the other one was still declared meets. `nil`
    # and not a refusal: a name that designates nothing is a caller's mistake to
    # answer, not an exception to propagate, and every caller here has an
    # answer for it.
    def france_connect_instance(name)
      variables = FRANCE_CONNECT[name]
      return nil if variables.nil?

      values = variables.transform_values { |variable| optional(variable) }
      return nil if values.each_value.any?(&:nil?)

      values = values.merge(FAKE_FRANCE_CONNECT_CREDENTIALS) if name == FranceConnectInstance::FAKE
      FranceConnectInstance.new(name:, **values)
    end

    # `nil` when the deployment declares no ProConnect, which leaves the console
    # shut and everything else running.
    def proconnect_instance
      values = PROCONNECT.transform_values { |variable| proconnect_value(variable) }
      return nil if values.each_value.any?(&:nil?)

      ProConnectInstance.new(**values)
    end

    # The environment first, and the development credentials where it is
    # empty: `config/credentials/development.yml.enc` carries, under
    # `proconnect:` and the keys of `PROCONNECT`, the identifiers of the
    # integration ProConnect a development machine presents, encrypted and
    # versioned. Read in `development` alone — in `test`, in continuous
    # integration and in production only the environment counts, whatever key
    # the process holds. Without the key the file reads as empty.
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

    # The key the delivery of the evidence is signed with, which
    # `/auth/public_keys` publishes beside the one above: one decrypts what a
    # service provider sends, this one signs what it receives. An EC key on
    # P-256, `DeliverySignature` signing in ES256.
    def delivery_signing_key_jwk = decode_jwk('DELIVERY_SIGNING_KEY_JWK_BASE64')

    # Distinct from `private_key_jwk`, and not by accident: that one opens the
    # beneficiary token a French service provider encrypts for this component,
    # this one opens what FranceConnect+ encrypts for the demonstration
    # procedure. Two interfaces, two correspondents, two keys.
    def france_connect_private_key_jwk = decode_jwk('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64')

    # The key the demonstration procedure signs the beneficiary token it emits
    # with, which this component then opens as it opens any requester's. An EC
    # key, `BeneficiaryToken` admitting ES256 and nothing else.
    def demo_signing_key_jwk = decode_jwk('DEMO_SIGNING_KEY_JWK_BASE64')

    # Whether a production request may name this `Host`: the host of
    # OOTS_FRANCE_URL, or the docker service name the gateway notifies under
    # (`NOTIFICATION_URL` of scripts/configure_domibus.sh) and, without TLS, the
    # worker delivers the demonstration's evidence to. Any other is refused by
    # `ActionDispatch::HostAuthorization`.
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
    # the specimen messages boot it without ever touching the log. REQUIRED
    # remains the guard — `config.ru` refuses to serve without the three.
    def audit_trail_encryption
      {
        primary_key: optional('AUDIT_TRAIL_PRIMARY_KEY'),
        deterministic_key: optional('AUDIT_TRAIL_DETERMINISTIC_KEY'),
        key_derivation_salt: optional('AUDIT_TRAIL_KEY_DERIVATION_SALT'),
      }
    end

    # Both or neither. Left empty, the two say « this deployment does not want
    # the dispositif », and everything runs as the owner of the tables, under
    # `AuditEvent#readonly?` alone. One alone says nothing of the kind — it is a
    # typo or a secret lost in a rotation — so the second read is `required`,
    # which names the one that is missing: answering `nil` would disarm the
    # engine-level guarantee on the exchange log without a word.
    def application_database_role
      return nil if APPLICATION_DATABASE_ROLE.each_value.none? { |name| optional(name) }

      APPLICATION_DATABASE_ROLE.transform_values { |name| required(name) }
    end

    def domibus_base_url = required('DOMIBUS_BASE_URL')

    # The password of `DomibusClient::LOGIN`, ours for calling the gateway.
    def domibus_password = required('DOMIBUS_PASSWORD')

    # The password Domibus puts on the calls it makes *to us*, configured on the
    # gateway under `wsplugin.push.auth.password` beside
    # `DomibusNotificationsController::LOGIN`. Distinct from the one above: the
    # two directions authenticate separately.
    def gateway_notification_password = required('GATEWAY_NOTIFICATION_PASSWORD')

    # The identifier of France's access point, named under `AccessPoint::SCHEME`.
    def domibus_sender_id = required('DOMIBUS_SENDER_ID')

    # The Common Services LCM access point, as the PMode loaded writes it:
    # « CS-LCM-AP » in chapter 3.6.3 §3.6, and one party for the UAT and another
    # for acceptance. Outside REQUIRED, as every setting of the LCM is: a
    # deployment that publishes nothing need not set them, and what submits —
    # `declaration:submit`, the evidence type form — reads them as it sends.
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

    def decode_jwk(name) = JSON.parse(Base64.decode64(required(name)))

    def permitted_hosts = [URI(oots_france_url).host&.downcase, GATEWAY_NOTIFICATION_HOST].compact

    # `EvidenceRequestsController` is the only reader, so the `verify!` that
    # `config.ru` runs in the web process already covers every process this
    # switch reaches. The refusal stays on the reader all the same, which is
    # where the grammar is.
    def evidence_request_switch = boolean_switch(EVIDENCE_REQUEST_SWITCH)

    # A value this cannot read is refused where it is read rather than
    # coalesced into one of the two answers.
    #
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
