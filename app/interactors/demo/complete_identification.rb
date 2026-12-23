module Demo
  # Each check refuses the whole identification rather than dropping what fails:
  # a portal answers for the identity its request carries (chapter 2.2 §2), and
  # half an attested identity is not one.
  class CompleteIdentification < ApplicationInteractor
    UNREACHABLE = [Faraday::ConnectionFailed, Faraday::SSLError, Faraday::TimeoutError, Faraday::ServerError,
                   AbandonedReadingError].freeze

    def call
      check_state
      refuse_announced_refusal
      check_instance

      context.identity = identity_behind(client.exchange(context.code))
    rescue FranceConnectError, Faraday::Error => e
      down?(e) ? unreachable(e.message) : refuse(e.message)
    end

    private

    def identity_behind(tokens)
      signed_id_token = token.signed(tokens.fetch('id_token'))
      claims = verified_id_token(signed_id_token)
      userinfo = token.open(client.userinfo(tokens.fetch('access_token')))
      check_same_person(claims, userinfo)

      accepted(claims, userinfo, signed_id_token)
    end

    def client = context.client ||= FranceConnectClient.new(instance:, redirect_uri:)

    def redirect_uri = context.redirect_uri || PublicAddress.demo_france_connect_sign_in

    # The FranceConnect+ the session names, never one taken from what came back,
    # which is the correspondent's word about itself.
    def instance = context.instance ||= Settings.france_connect_instance(expected[:name])

    def token = context.token ||= FranceConnectToken.new(client:)

    def expected = context.expected.to_h.symbolize_keys

    # FranceConnect+ sends the browser back with `error` in place of `code` when
    # it declines: the reason is the portal's own, and is relayed rather than
    # replaced — once the `state` says the return is this departure's, since
    # anyone can write a link carrying an `error` (RFC 6749 §4.1.2.1, §10.12).
    def refuse_announced_refusal
      return if context.announced_error.blank?

      refuse(I18n.t('interactors.demo.complete_identification.refused_by_portal',
        error: context.announced_error, description: context.error_description.presence ||
          I18n.t('interactors.demo.complete_identification.no_description')))
    end

    # A `state` absent or different marks a return nothing in this session asked
    # for — a code replayed from history, or one someone else obtained.
    def check_state
      return if matches?(expected[:state], context.state)

      refuse(I18n.t('interactors.demo.complete_identification.unexpected_state'))
    end

    # Refused before the code is exchanged with anyone: there is no
    # correspondent to present it to, and choosing one would be choosing for the
    # session.
    def check_instance
      return unless instance.nil?

      refuse(I18n.t('interactors.demo.complete_identification.undeclared_france_connect',
        name: expected[:name].presence || I18n.t('interactors.demo.complete_identification.unnamed_france_connect')))
    end

    def matches?(expected, received)
      expected.present? && ActiveSupport::SecurityUtils.secure_compare(expected.to_s, received.to_s)
    end

    def verified_id_token(signed_id_token)
      claims = token.claims(signed_id_token, iss: client.issuer, verify_iss: true,
        aud: client.client_id, verify_aud: true)

      check_nonce(claims)
      check_level(claims)

      claims
    end

    def check_nonce(claims)
      return if matches?(expected[:nonce], claims['nonce'])

      refuse(I18n.t('interactors.demo.complete_identification.unexpected_nonce'))
    end

    # « Il est de la responsabilité du fournisseur de service de s'assurer que le
    # niveau retourné est au moins égal ou supérieur à celui demandé. »
    def check_level(claims)
      return if FranceConnectIdentity.reaches?(claims['acr'], FranceConnectClient::REQUESTED_ACR)

      refuse(I18n.t('interactors.demo.complete_identification.level_too_low',
        reached: claims['acr'].presence || I18n.t('interactors.demo.complete_identification.no_level'),
        requested: FranceConnectClient::REQUESTED_ACR))
    end

    def check_same_person(claims, userinfo)
      return if claims['sub'].present? && claims['sub'] == userinfo['sub']

      refuse(I18n.t('interactors.demo.complete_identification.subjects_differ'))
    end

    def accepted(claims, userinfo, signed_id_token)
      identity = FranceConnectIdentity.new(id_token: claims, userinfo:, signed_id_token:,
        france_connect: instance.name).identity
      return identity if identity.valid?

      refuse(identity.errors.full_messages.join(', '))
    end

    # Logged as much as shown: several of these refusals name a security
    # anomaly, and the operator's flash cannot be read back after the fact.
    def refuse(reason)
      Rails.logger.warn(LogLine.t('interactors.demo.complete_identification.refused', reason: LogLine.one_line(reason)))

      fail_with_error(:identification_refused, errors: [reason])
    end

    def unreachable(reason)
      Rails.logger.error(LogLine.t('interactors.demo.complete_identification.unreachable', reason: LogLine.one_line(reason)))
      context.unreachable = true

      fail_with_error(:identification_refused, errors: [reason])
    end

    def down?(error) = UNREACHABLE.any? { |family| error.is_a?(family) || error.cause.is_a?(family) }
  end
end
