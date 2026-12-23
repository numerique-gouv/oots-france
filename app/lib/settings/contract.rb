module Settings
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
    end

    private

    # `evidence_request_enabled?` raises on a value that is neither `true` nor
    # `false`: reading it here lets that refusal through.
    def reject_unless_evidence_request_switch_readable = Settings.evidence_request_enabled?

    def reject_unless_present
      missing = REQUIRED.reject { |name| filled?(name) }
      return if missing.empty?

      refuse(I18n.t('lib.settings.missing', names: missing.join(', ')))
    end

    # `R-EDM-ERR-C004` and `R-EDM-RESP-C039` (FATAL) hold the scheme France
    # announces itself under to the forms `IdentifierScheme.agent_scheme?` reads:
    # a value outside them is refused here rather than in every answer.
    def reject_unless_french_provider_scheme
      name = 'FRENCH_PROVIDER_ID_SCHEME'
      scheme = ENV.fetch(name, nil)
      return if !filled?(name) || IdentifierScheme.agent_scheme?(scheme)

      refuse(I18n.t('lib.settings.french_provider_scheme', name:, value: scheme))
    end

    # A declaration begun and left with holes would serve a card leading to a
    # refusal known in advance, or none at all without a word.
    def reject_unless_france_connect_whole
      holes = FRANCE_CONNECT.each_value.select { |variables| partly_declared?(variables) }
        .flat_map { |variables| variables.each_value.reject { |name| filled?(name) } }
      return if holes.empty?

      refuse(I18n.t('lib.settings.france_connect_incomplete', names: holes.join(', ')))
    end

    def reject_unless_a_france_connect_declared
      return if FRANCE_CONNECT.each_value.any? { |variables| complete?(variables) }

      refuse(I18n.t('lib.settings.france_connect_absent',
        fake: FRANCE_CONNECT.fetch(FranceConnectInstance::FAKE).values.join(', '), real: FRANCE_CONNECT.fetch('real').values.join(', ')))
    end

    # The fake lets whoever reaches the demonstration type an identity by hand,
    # anyone's: harmless where every directory and API answers in test, not
    # where they answer about real people.
    def reject_fake_france_connect_in_production
      fake = FRANCE_CONNECT.fetch(FranceConnectInstance::FAKE)
      markers = production_markers
      return if markers.empty? || !complete?(fake)

      refuse(I18n.t('lib.settings.fake_france_connect_in_production',
        fake: fake.values.join(', '), production: markers.join(', ')))
    end

    def production_markers
      { 'COMMON_SERVICES_ENVIRONMENT' => production_directories?,
        'API_PARTICULIER_URL' => real_api_particulier? }.select { |_name, production| production }.keys
    end

    # Case ignored: a DNS name is, so `PROD` resolves the directories of
    # production as surely as `prod`.
    def production_directories? = ENV.fetch('COMMON_SERVICES_ENVIRONMENT', '').strip.casecmp?('prod')

    def real_api_particulier? = ENV.fetch('API_PARTICULIER_URL', '').strip.delete_suffix('/') != API_PARTICULIER_STAGING

    # None leaves the console shut and the exchanges running, which a deployment
    # may want; one begun and left with holes would show a button leading to a
    # refusal known in advance.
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

    def partly_declared?(variables)
      !complete?(variables) && variables.each_value.any? { |name| filled?(name) }
    end

    def complete?(variables) = variables.each_value.all? { |name| filled?(name) }

    def filled?(name) = ENV.fetch(name, nil).to_s.strip.present?

    def reject_unless_france_connect_algorithm
      key = france_connect_key
      return refuse(I18n.t('lib.settings.france_connect_key_unreadable')) if key.nil?

      algorithm = key['alg']
      return if algorithm.in?(FRANCE_CONNECT_KEY_ALGORITHMS)

      expected = FRANCE_CONNECT_KEY_ALGORITHMS.join(', ')
      return refuse(I18n.t('lib.settings.france_connect_algorithm_absent', expected:)) if algorithm.blank?

      refuse(I18n.t('lib.settings.france_connect_algorithm', algorithm:, expected:))
    end

    # On any other curve, a key fails at its first signature instead — midway
    # through an exchange, and far from anything this deployment can read.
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
    # signature. Rescued broadly: what a malformed JWK raises shares no common
    # parent.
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

    def france_connect_key = decoded_jwk('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64')

    def decoded_jwk(name)
      key = JSON.parse(Base64.decode64(ENV.fetch(name, '')))
      key if key.is_a?(Hash)
    rescue JSON::ParserError
      nil
    end

    def refuse(message) = raise(ConfigurationError, message)
  end
end
