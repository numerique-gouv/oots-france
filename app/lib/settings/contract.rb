module Settings
  # What the environment must satisfy for the application to answer at all,
  # checked once at startup: by `config.ru` for the web process, and by
  # `config/initializers/verify_settings.rb` for the worker.
  #
  # Separate from `Settings`, which reads: a reader answers a question, a
  # contract refuses. Every rule names all its offenders at once — correcting
  # one to discover the next on the following deployment is the round trip this
  # check exists to spare.
  class Contract
    def verify!
      reject_unless_evidence_request_switch_readable
      reject_unless_present
      reject_unless_french_provider_scheme
      reject_unless_france_connect_whole
      reject_unless_a_france_connect_declared
      reject_fake_france_connect_in_production
      reject_unless_france_connect_algorithm
      reject_unless_signing_curves
      reject_unless_proconnect_whole
      reject_unless_agent_domains
      reject_unless_requesters_readable
    end

    private

    # A rule with no assertion of its own: `evidence_request_enabled?` raises on
    # a value that is neither `true` nor `false`, and reading it here lets that
    # refusal through rather than restating it. First, so a mistyped control
    # over requesting refuses the start before anything else is judged.
    def reject_unless_evidence_request_switch_readable = Settings.evidence_request_enabled?

    def reject_unless_present
      missing = REQUIRED.reject { |name| filled?(name) }
      return if missing.empty?

      refuse(I18n.t('lib.settings.missing', names: missing.join(', ')))
    end

    # The scheme France announces itself under, on the error response and as the
    # issuer of its test evidence: `R-EDM-ERR-C004` and `R-EDM-RESP-C039`
    # (FATAL) hold it to the forms `IdentifierScheme.agent_scheme?` reads. A
    # deployment takes the one its Data Service Directory entry publishes, so a
    # value outside them is refused here rather than in every answer.
    def reject_unless_french_provider_scheme
      name = 'TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS'
      scheme = ENV.fetch(name, nil)
      return if !filled?(name) || IdentifierScheme.agent_scheme?(scheme)

      refuse(I18n.t('lib.settings.french_provider_scheme', name:, value: scheme))
    end

    # The real FranceConnect+ is declared by its three variables, or not at all
    # — the fake, by its address alone, leaves no hole: one begun and left with
    # holes would serve a card leading to a refusal known in advance, or none at
    # all without a word. The refusal names every variable the declaration
    # lacks, so that a file with an issuer and no credentials is corrected in
    # one pass.
    def reject_unless_france_connect_whole
      holes = FRANCE_CONNECT.each_value.select { |variables| partly_declared?(variables) }
        .flat_map { |variables| variables.each_value.reject { |name| filled?(name) } }
      return if holes.empty?

      refuse(I18n.t('lib.settings.france_connect_incomplete', names: holes.join(', ')))
    end

    # And the demonstration needs one of them: neither is in REQUIRED, a
    # deployment declaring the fake, the real one, or both, so what is mandatory
    # is that at least one be there.
    #
    # After the rule above, which has already refused a declaration with holes:
    # what is left is the file that declares nothing at all, and the refusal
    # names the address of the fake and the three variables of the real one.
    def reject_unless_a_france_connect_declared
      return if FRANCE_CONNECT.each_value.any? { |variables| complete?(variables) }

      refuse(I18n.t('lib.settings.france_connect_absent',
        fake: FRANCE_CONNECT.fetch('fake').values.join(', '), real: FRANCE_CONNECT.fetch('real').values.join(', ')))
    end

    # The fake lets whoever reaches the demonstration type an identity by hand,
    # anyone's: harmless where every directory and API answers in test, not
    # where they answer about real people. A deployment of production is
    # recognised by the directories it joins, or by an API Particulier other
    # than its staging.
    def reject_fake_france_connect_in_production
      fake = FRANCE_CONNECT.fetch('fake')
      markers = production_markers
      return if markers.empty? || !complete?(fake)

      refuse(I18n.t('lib.settings.fake_france_connect_in_production',
        fake: fake.values.join(', '), production: markers.join(', ')))
    end

    def production_markers
      { 'ENVIRONNEMENT_SERVICES_COMMUNS' => production_directories?,
        'URL_API_PARTICULIER' => real_api_particulier? }.select { |_name, production| production }.keys
    end

    # Case ignored: a DNS name is, so `PROD` resolves the directories of
    # production as surely as `prod`.
    def production_directories? = ENV.fetch('ENVIRONNEMENT_SERVICES_COMMUNS', '').strip.casecmp?('prod')

    def real_api_particulier? = ENV.fetch('URL_API_PARTICULIER', '').strip.delete_suffix('/') != API_PARTICULIER_STAGING

    # The ProConnect of the console, all three or none — counting what the
    # development credentials fill in, as `Settings.proconnect_value` reads it:
    # none leaves the console
    # shut and the exchanges running, which a deployment may want; one begun and
    # left with holes would show a button leading to a refusal known in advance.
    def reject_unless_proconnect_whole
      declared = PROCONNECT.each_value.group_by { |name| Settings.proconnect_value(name).present? }
      return unless declared.key?(true) && declared.key?(false)

      refuse(I18n.t('lib.settings.proconnect_incomplete', names: declared.fetch(false).join(', ')))
    end

    # Whatever ProConnect is declared, the console must know whom it admits: an
    # empty list would turn every agent away, which no deployment means.
    def reject_unless_agent_domains
      return if Settings.proconnect_agent_domains.any?

      refuse(I18n.t('lib.settings.agent_domains_absent', name: AGENT_DOMAINS))
    end

    # Faraday hands each requester's `url` to `URI` untouched, to fetch its keys
    # and to deliver its evidence: a value `URI.parse` rejects, or that names no
    # HTTP host, would pass startup and fail only at that first use. Judged as
    # written, a leading space included, since that is what the request receives.
    #
    # After `reject_unless_present`, which has already refused an empty value.
    def reject_unless_requesters_readable
      requesters = decoded_requesters
      return refuse(I18n.t('lib.settings.requesters_unreadable', name: EVIDENCE_REQUESTERS)) if requesters.nil?

      malformed = requesters.reject { |_siret, requester| http_address?(requester['url']) }
      return if malformed.empty?

      refuse(I18n.t('lib.settings.requesters_url_malformed',
        name: EVIDENCE_REQUESTERS, entries: malformed.map { |siret, requester| requester_offender(siret, requester) }.join(', ')))
    end

    # An object of objects, or `nil`: read here rather than through `Settings`
    # for the reason `decoded_jwk` gives.
    def decoded_requesters
      requesters = JSON.parse(ENV.fetch(EVIDENCE_REQUESTERS, ''))
      requesters if requesters.is_a?(Hash) && requesters.each_value.all?(Hash)
    rescue JSON::ParserError
      nil
    end

    def http_address?(url)
      uri = URI.parse(url.to_s)
      uri.is_a?(URI::HTTP) && uri.host.present?
    rescue URI::InvalidURIError
      false
    end

    def requester_offender(siret, requester)
      url = requester['url'].to_s
      I18n.t('lib.settings.requesters_url_entry',
        siret:, url: url.empty? ? I18n.t('lib.settings.unnamed_member') : url)
    end

    # Some of its three filled and not all: a declaration begun and left
    # unfinished, which is the only shape the rule above refuses — all three, or
    # none of them, are both legitimate.
    def partly_declared?(variables)
      !complete?(variables) && variables.each_value.any? { |name| filled?(name) }
    end

    def complete?(variables) = variables.each_value.all? { |name| filled?(name) }

    def filled?(name) = ENV.fetch(name, nil).to_s.strip.present?

    # `FRANCE_CONNECT_KEY_ALGORITHMS` says which two are admitted, and why they
    # are refused here rather than at the exchange.
    #
    # After `reject_unless_present`, which has already refused an empty value:
    # what is left is a value decoding to no JWK at all, and a JWK declaring no
    # usable `alg`. A JWK carries none of its own accord, so the two refusals
    # are distinct — one names a value to rewrite, the other a member to add.
    def reject_unless_france_connect_algorithm
      key = france_connect_key
      return refuse(I18n.t('lib.settings.france_connect_key_unreadable')) if key.nil?

      algorithm = key['alg']
      return if algorithm.in?(FRANCE_CONNECT_KEY_ALGORITHMS)

      expected = FRANCE_CONNECT_KEY_ALGORITHMS.join(', ')
      return refuse(I18n.t('lib.settings.france_connect_algorithm_absent', expected:)) if algorithm.blank?

      refuse(I18n.t('lib.settings.france_connect_algorithm', algorithm:, expected:))
    end

    # The keys this deployment signs with, and the one algorithm
    # `BeneficiaryToken::SIGNATURE` admits. Refused here for the reason the rule
    # above is: on any other curve, a key fails at its first signature instead —
    # midway through an exchange, and far from anything this deployment can read.
    # Every offending key named at once.
    def reject_unless_signing_curves
      offences = SIGNING_KEYS.filter_map { |name| signing_offence(name) }
      refuse(offences.join(' ')) if offences.any?
    end

    def signing_offence(name)
      key = decoded_jwk(name)
      return I18n.t('lib.settings.signing_key_unreadable', name:) if key.nil?
      return signing_curve_offence(name, key) unless [key['kty'], key['crv']] == SIGNING_CURVE

      I18n.t('lib.settings.signing_key_unusable', name:) unless private_key?(key)
    end

    # Built here, as the first signature would build it: a public key passes the
    # curve, and so does a point off it, and either would fail at the first
    # signature — midway through an exchange. Rescued broadly for the reason
    # `Demo::BeneficiaryTokenWriter#read_key` gives: what a malformed JWK raises
    # shares no common parent.
    def private_key?(key)
      JWT::JWK.new(key).signing_key.private?
    rescue StandardError
      false
    end

    def signing_curve_offence(name, key)
      I18n.t('lib.settings.signing_curve', name:,
        kty: key['kty'].presence || I18n.t('lib.settings.unnamed_member'),
        crv: key['crv'].presence || I18n.t('lib.settings.unnamed_member'))
    end

    def france_connect_key = decoded_jwk('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64')

    # Read here rather than through `Settings`, which raises what a contract
    # answers: a malformed value is an offence to name, not an exception to
    # propagate.
    def decoded_jwk(name)
      key = JSON.parse(Base64.decode64(ENV.fetch(name, '')))
      key if key.is_a?(Hash)
    rescue JSON::ParserError
      nil
    end

    def refuse(message) = raise(ConfigurationError, message)
  end
end
