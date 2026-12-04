# Single door onto the environment.
#
# One door and not several, because a variable read at its point of use is a
# variable nobody validates: an absent decryption key surfaces mid-request as a
# deserialisation error, an absent delay makes every request time out at once,
# and a URL captured when a file loads freezes for the life of the process.
# `verify!` fails at startup instead, on the whole of REQUIRED at once.
module Settings
  # Absent or blank, these leave the application unable to answer anything.
  REQUIRED = %w[
    IDENTIFIANT_FOURNISSEUR_FRANCAIS
    TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS
    NOM_FOURNISSEUR_FRANCAIS
    URL_OOTS_FRANCE
    IDENTIFIANT_REQUETEUR_DEMARCHE
    IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE
    DONNEES_REQUETEURS
    CLE_PRIVEE_JWK_EN_BASE64
    CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64
    CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64
    CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64
    URL_BASE_DOMIBUS
    LOGIN_API_REST
    MOT_DE_PASSE_API_REST
    IDENTIFIANT_EXPEDITEUR_DOMIBUS
    TYPE_IDENTIFIANT_EXPEDITEUR_DOMIBUS
    SUFFIXE_IDENTIFIANTS_DOMIBUS
    LOGIN_NOTIFICATION_DOMIBUS
    MOT_DE_PASSE_NOTIFICATION_DOMIBUS
    ENVIRONNEMENT_SERVICES_COMMUNS
    PAYS_SERVICES_COMMUNS
    DUREE_CACHE_SERVICES_COMMUNS
    DELAI_MAX_SERVICES_COMMUNS
    DEBIT_MAX_RESOLUTION_PAR_MINUTE
    CERTIFICATS_SERVICES_COMMUNS
    DELAI_MAX_ATTENTE_DOMIBUS
    CLE_CHIFFREMENT_JOURNAL
    CLE_CHIFFREMENT_DETERMINISTE_JOURNAL
    SEL_DERIVATION_CLES_JOURNAL
    DUREE_RETENTION_JOURNAL_MOIS
    DELAI_RESERVATION_REMISE_MINUTES
    DELAI_REDIRECTION_FOURNISSEUR_MINUTES
    DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES
    DELAI_REDIRECTION_REQUETEUR_MINUTES
    DELAI_PREVISUALISATION_REQUETEUR_MINUTES
    URL_API_PARTICULIER
    JETON_API_PARTICULIER
    SIRET_DESTINATAIRE_API_PARTICULIER
  ].freeze

  # Those of REQUIRED that are read as numbers. Their format is verified at
  # startup like their presence: a delay of « bientôt » would otherwise pass
  # `verify!` and fail on the first request, which is the whole point of
  # checking here rather than at the point of use.
  NUMERIC = %w[
    DUREE_CACHE_SERVICES_COMMUNS DELAI_MAX_SERVICES_COMMUNS DUREE_RETENTION_JOURNAL_MOIS
    DELAI_RESERVATION_REMISE_MINUTES DELAI_REDIRECTION_FOURNISSEUR_MINUTES
    DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES DELAI_REDIRECTION_REQUETEUR_MINUTES
    DELAI_PREVISUALISATION_REQUETEUR_MINUTES DELAI_MAX_ATTENTE_DOMIBUS
    DEBIT_MAX_RESOLUTION_PAR_MINUTE
  ].freeze

  # The two columns of the timeout table of chapter 4.4.3, asked of a deployment
  # that provides the dispositif and of no other: « The configuration shall
  # control whether timeout handling is provided and, if yes, the maximum
  # duration ». `Settings::Contract` composes them with REQUIRED and NUMERIC
  # only when the switch below leaves the dispositif on.
  TIMEOUTS = %w[DELAI_EXPIRATION_REQUETEUR_MINUTES DELAI_EXPIRATION_FOURNISSEUR_MINUTES].freeze

  # The other half of that sentence: whether timeout handling is provided at
  # all. Left empty the dispositif applies — a deployment saying nothing is one
  # that wants the behaviour the chapter describes — and only `false` takes it
  # away.
  TIMEOUT_SWITCH = 'AVEC_DELAI_EXPIRATION'.freeze

  # What keeps the requesting side shut until the system is homologated — a
  # decision of this deployment, which no chapter names. The default is the
  # reverse of the switch above: left empty it stays shut, and only `true`
  # opens it.
  EVIDENCE_REQUEST_SWITCH = 'AVEC_REQUETE_PIECE_JUSTIFICATIVE'.freeze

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
  SIGNING_KEYS = %w[CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64 CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64].freeze

  # Article 17(4) of the implementing regulation, as a floor: a member state may
  # keep the exchange log longer, never less.
  LAWFUL_RETENTION_MONTHS = 12

  # The restricted role `web` and `worker` connect with. Optional, but paired.
  APPLICATION_DATABASE_ROLE = {
    username: 'UTILISATEUR_APPLICATIF_BASE_DE_DONNEES',
    password: 'MOT_DE_PASSE_APPLICATIF_BASE_DE_DONNEES',
  }.freeze

  # The FranceConnect+ a deployment may declare, each by its issuer and its own
  # two credentials, in the order the home page of the demonstration offers
  # them. Outside REQUIRED because a deployment declares one, the other or both:
  # what is mandatory is that at least one be complete, and a declaration begun
  # be finished, which `Settings::Contract` is what refuses.
  #
  # The names say which of the two they declare, so that editing the file cannot
  # fill half of one with half of the other. No value of the fake is written
  # here — its own constants live in `features/support/fake_france_connect/`.
  FRANCE_CONNECT = {
    'real' => { issuer: 'URL_VRAI_FRANCE_CONNECT',
                client_id: 'IDENTIFIANT_CLIENT_VRAI_FRANCE_CONNECT',
                client_secret: 'SECRET_CLIENT_VRAI_FRANCE_CONNECT' },
    'fake' => { issuer: 'URL_FAUX_FRANCE_CONNECT',
                client_id: 'IDENTIFIANT_CLIENT_FAUX_FRANCE_CONNECT',
                client_secret: 'SECRET_CLIENT_FAUX_FRANCE_CONNECT' },
  }.freeze

  # The staging of API Particulier, the address `.env.oots.template` gives
  # `URL_API_PARTICULIER`: a deployment joining any other reads real people's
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
    issuer: 'URL_PROCONNECT',
    client_id: 'IDENTIFIANT_CLIENT_PROCONNECT',
    client_secret: 'SECRET_CLIENT_PROCONNECT',
  }.freeze

  # The email domains whose agents the console admits, separated by commas.
  # ProConnect filters nothing on a service provider's behalf: « c'est à vous de
  # vérifier si l'utilisateur authentifié a le droit d'accéder à votre service ».
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/restriction_acces
  AGENT_DOMAINS = 'DOMAINES_AGENTS_PROCONNECT'.freeze

  # What `Directories::EvidenceRequesters` reads, and `Settings::Contract`
  # refuses at startup when it would fail a request instead.
  EVIDENCE_REQUESTERS = 'DONNEES_REQUETEURS'.freeze

  # The docker service name the gateway notifies under, a host and not a
  # variable: scripts/configure_domibus.sh composes its `URL_NOTIFICATION` so.
  GATEWAY_NOTIFICATION_HOST = 'web'.freeze

  # Optional, one per Common Service, keyed by the name `CommonServicesInstance` uses.
  COMMON_SERVICES_BASE_URLS = {
    'eb' => 'URL_BASE_EVIDENCE_BROKER',
    'dsd' => 'URL_BASE_DATA_SERVICE_DIRECTORY',
  }.freeze

  class << self
    def verify! = Contract.new.verify!

    def evidence_request_enabled? = evidence_request_switch == 'true'

    # Chapter 4.4.3 lets a deployment provide no timeout handling at all, and
    # the two conditionals it writes — one per role — then have a false
    # antecedent: the sweep gives no exchange up and France answers the evidence
    # rather than `EDM:ERR:0005`. Which is the behaviour of an absent timeout,
    # not of an infinite one.
    def timeout_enabled? = timeout_switch != 'false'

    def french_provider_identity
      {
        id: required('IDENTIFIANT_FOURNISSEUR_FRANCAIS'), type_id: required('TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS'),
        name: required('NOM_FOURNISSEUR_FRANCAIS'),
      }
    end

    # API Particulier, which France reads the student status from: where it
    # answers, the token — the staging's public one, or the one DataPass delivered
    # for another address —, and the SIRET the habilitation
    # names, which the endpoint verifies (`recipient`).
    def api_particulier_url = required('URL_API_PARTICULIER').delete_suffix('/')

    def api_particulier_token = required('JETON_API_PARTICULIER')

    def api_particulier_recipient = required('SIRET_DESTINATAIRE_API_PARTICULIER')

    # Where this deployment answers, and the origin the three addresses declared
    # to FranceConnect+ are built on. Read here and never from the request: the
    # portal refuses a `redirect_uri` it was not given, so one derived from a
    # `Host` header would fail on the header an attacker sets, and only there.
    def oots_france_url = required('URL_OOTS_FRANCE').delete_suffix('/')

    # The FranceConnect+ this deployment declares, in the order `FRANCE_CONNECT`
    # writes them: what the home page of the demonstration offers a card for.
    def france_connect_instances = FRANCE_CONNECT.keys.filter_map { |name| france_connect_instance(name) }

    # The one France's preview space sends a user to, offering no choice: the
    # real FranceConnect+ wherever it is declared, the fake otherwise — the
    # fake being what the suite and a development machine play.
    def preview_france_connect_instance = france_connect_instance('real') || france_connect_instance('fake')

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

    def private_key_jwk = decode_jwk('CLE_PRIVEE_JWK_EN_BASE64')

    # The key the delivery of the evidence is signed with, which
    # `/auth/cles_publiques` publishes beside the one above: one decrypts what a
    # service provider sends, this one signs what it receives. An EC key on
    # P-256, `DeliverySignature` signing in ES256.
    def delivery_signing_key_jwk = decode_jwk('CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64')

    # Distinct from `private_key_jwk`, and not by accident: that one opens the
    # beneficiary token a French service provider encrypts for this component,
    # this one opens what FranceConnect+ encrypts for the demonstration
    # procedure. Two interfaces, two correspondents, two keys.
    def france_connect_private_key_jwk = decode_jwk('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64')

    # The key the demonstration procedure signs the beneficiary token it emits
    # with, which this component then opens as it opens any requester's. An EC
    # key, `BeneficiaryToken` admitting ES256 and nothing else.
    def demo_signing_key_jwk = decode_jwk('CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64')

    # The SIRET the demonstration procedure is declared under in
    # `DONNEES_REQUETEURS`, and which its tokens name in `iss`. Distinct from
    # `IDENTIFIANT_FOURNISSEUR_FRANCAIS`: the procedure plays C1 where that one
    # plays C4, and the demonstration looping France to France is a fact of the
    # setup, not an identity the TDD give the two roles.
    def demo_requester_id = required('IDENTIFIANT_REQUETEUR_DEMARCHE')

    # The SIRET the public entrance of the demonstration asks under, declared
    # in `DONNEES_REQUETEURS` beside the console's: the journal then tells a
    # visitor's requests from an agent's by the requester alone.
    def public_demo_requester_id = required('IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE')

    def evidence_requesters_data = JSON.parse(required(EVIDENCE_REQUESTERS))

    # Whether a production request may name this `Host`: the host of
    # URL_OOTS_FRANCE, that of a requester's `url` — the demonstration procedure
    # is served under it —, or the docker service name the gateway notifies
    # under (`URL_NOTIFICATION` of scripts/configure_domibus.sh). Any other is
    # refused by `ActionDispatch::HostAuthorization`.
    def permitted_host?(host)
      permitted_hosts.include?(host.to_s.sub(/:\d+\z/, '').downcase)
    end

    # `acc` or `prod`, and the country whose NAPTR record names the instance to
    # query: chapter 3.4 lets a member state run its own.
    def common_services_environment = required('ENVIRONNEMENT_SERVICES_COMMUNS')

    def common_services_country_code = required('PAYS_SERVICES_COMMUNS')

    def common_services_cache_duration = whole('DUREE_CACHE_SERVICES_COMMUNS').seconds

    def common_services_timeout = whole('DELAI_MAX_SERVICES_COMMUNS').to_f / 1000

    def common_services_certificates = required('CERTIFICATS_SERVICES_COMMUNS')

    def resolution_rate_limit = whole('DEBIT_MAX_RESOLUTION_PAR_MINUTE')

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
        primary_key: optional('CLE_CHIFFREMENT_JOURNAL'),
        deterministic_key: optional('CLE_CHIFFREMENT_DETERMINISTE_JOURNAL'),
        key_derivation_salt: optional('SEL_DERIVATION_CLES_JOURNAL'),
      }
    end

    # Article 17(4) of the implementing regulation sets twelve months, and says
    # so as a floor: a member state may keep them longer, hence a setting.
    def audit_trail_retention = whole('DUREE_RETENTION_JOURNAL_MOIS').months

    # The two columns of the timeout table of chapter 4.4.3, « ER side » and
    # « EP side », in the unit the chapter asks for: « all timeout intervals
    # within the system should be expressed in minutes ». The first must exceed
    # the second, which `Settings::Contract` refuses to start without.
    def requester_timeout = whole('DELAI_EXPIRATION_REQUETEUR_MINUTES').minutes

    def provider_timeout = whole('DELAI_EXPIRATION_FOURNISSEUR_MINUTES').minutes

    # How long `Exchange#claim_delivery!` holds a handover under way. Not a
    # timeout of chapter 4.4.3 but a guard against two workers handing the same
    # evidence over, so it is configured and read whether or not the dispositif
    # applies — and the method it serves says what the value arbitrates.
    def delivery_lease = whole('DELAI_RESERVATION_REMISE_MINUTES').minutes

    # T2 and T3 of chapter 4.4 §4.4.3, provider side: how long France waits for
    # the user to reach its preview space and for the second request, then for
    # the user to decide once that request has arrived. Outside `TIMEOUTS`:
    # what the preview space keeps of a user cannot outlive them, so they apply
    # whether or not the timeout dispositif does.
    def preview_redirection_timeout = whole('DELAI_REDIRECTION_FOURNISSEUR_MINUTES').minutes

    def preview_decision_timeout = whole('DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES').minutes

    # T2 and T3 again, requester side: how long an exchange a correspondent
    # sent to a preview waits for the portal to confirm, then for the second
    # response once the second request is out. Required whatever the
    # dispositif, like their provider counterparts: the return address of
    # chapter 4.9 §5 is « time-limited » in its own right, and reads T3. Only
    # the closing of exchanges by `Exchange.expired` obeys the switch.
    def requester_redirection_timeout = whole('DELAI_REDIRECTION_REQUETEUR_MINUTES').minutes

    def requester_decision_timeout = whole('DELAI_PREVISUALISATION_REQUETEUR_MINUTES').minutes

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

    def domibus_base_url = required('URL_BASE_DOMIBUS')

    # Bounds both the opening of the connection and the wait for the answer,
    # on every call to the gateway, WS plugin and REST alike.
    def domibus_timeout = whole('DELAI_MAX_ATTENTE_DOMIBUS').to_f / 1000

    def domibus_credentials
      { login: required('LOGIN_API_REST'), password: required('MOT_DE_PASSE_API_REST') }
    end

    # The credentials Domibus puts on the calls it makes *to us*, configured on
    # the gateway under `wsplugin.push.auth.*`. Distinct from the ones above,
    # which are ours for calling it: the two directions authenticate separately.
    def gateway_notification_credentials
      {
        login: required('LOGIN_NOTIFICATION_DOMIBUS'),
        password: required('MOT_DE_PASSE_NOTIFICATION_DOMIBUS'),
      }
    end

    def domibus_sender
      { id: required('IDENTIFIANT_EXPEDITEUR_DOMIBUS'), type_id: required('TYPE_IDENTIFIANT_EXPEDITEUR_DOMIBUS') }
    end

    def identifier_suffix = required('SUFFIXE_IDENTIFIANTS_DOMIBUS')

    # The Common Services LCM access point, as the PMode loaded writes it:
    # « CS-LCM-AP » in chapter 3.6.3 §3.6, and one party for the UAT and another
    # for acceptance. Outside REQUIRED, as every setting of the LCM is: a
    # deployment that publishes nothing need not set them, and what submits —
    # `declaration:submit`, the evidence type form — reads them as it sends.
    def lcm_party = required('IDENTIFIANT_PARTIE_LCM')

    # The `originalSender` of a submission, « the identifier of the competent
    # Member State authority », under one of the two schemes §3.6 admits.
    def lcm_authority
      name = 'TYPE_IDENTIFIANT_AUTORITE_LCM'
      scheme = required(name)
      raise ConfigurationError, I18n.t('lib.settings.lcm_authority_scheme', name:, value: scheme) unless IdentifierScheme.agent_scheme?(scheme)

      { id: required('IDENTIFIANT_AUTORITE_LCM'), type_id: scheme }
    end

    # How long a submission waits for its answer before another may leave:
    # chapter 3.6.3 promises no delay. Read again wherever a submission sent is
    # shown — the waiting page, the list of requirements.
    def lcm_response_timeout = whole('DELAI_REPONSE_LCM_MINUTES').minutes

    private

    def decode_jwk(name) = JSON.parse(Base64.decode64(required(name)))

    def permitted_hosts
      configured = [oots_france_url, *evidence_requesters_data.values.filter_map { it['url'] }]
      [*configured.filter_map { URI(it).host&.downcase }, GATEWAY_NOTIFICATION_HOST]
    end

    def whole?(value) = Integer(value, exception: false)&.positive? || false

    def whole(name)
      value = required(name)
      return Integer(value) if whole?(value)

      raise ConfigurationError,
        I18n.t('lib.settings.not_whole', names: I18n.t('lib.settings.not_whole_entry', name:, value:))
    end

    # `Settings::Contract` refuses the same value at startup, but only the web
    # process and the worker read that contract, so anywhere else — the Rake
    # task that renders the messages, a console — the sweep and the answer
    # would both read a malformed switch that nothing had ever looked at.
    def timeout_switch = boolean_switch(TIMEOUT_SWITCH)

    # `EvidenceRequestsController` is the only reader, so the `verify!` that
    # `config.ru` runs in the web process already covers every process this
    # switch reaches. The refusal stays on the reader all the same, which is
    # where the grammar is.
    def evidence_request_switch = boolean_switch(EVIDENCE_REQUEST_SWITCH)

    # Like `whole`, and for its reason: a value this cannot read is refused
    # where it is read rather than coalesced into one of the two answers.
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
