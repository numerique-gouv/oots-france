module Demo
  # The return from FranceConnect+, from the authorization code to the identity
  # the demonstration holds.
  #
  # Everything that could make the identity not be the one this departure asked
  # for is checked here, and each check refuses the whole identification rather
  # than dropping what fails: a portal answers for the identity its request
  # carries (chapter 2.2 §2), and half an attested identity is not one.
  class CompleteIdentification < ApplicationInteractor
    # FranceConnect+ not reached, failing on its side — a 5xx, even when
    # `FranceConnectClient` relays its motivation as a `FranceConnectError` —,
    # or serving a key set whose reading was abandoned.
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

    # The FranceConnect+ this return departed on, named by the session and
    # looked up among those the deployment declares — never taken from what
    # came back, which is the correspondent's word about itself.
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

    # The departure this return belongs to. Absent, it is a return nothing in
    # this session asked for — a code replayed from history, or one someone else
    # obtained.
    def check_state
      return if matches?(expected[:state], context.state)

      refuse(I18n.t('interactors.demo.complete_identification.unexpected_state'))
    end

    # The departure named a FranceConnect+ this deployment no longer declares —
    # a session written when it still did, or a departure that never happened.
    # Refused here, before the code is exchanged with anyone: there is no
    # correspondent to present it to, and choosing one would be choosing for the
    # session.
    def check_instance
      return unless instance.nil?

      refuse(I18n.t('interactors.demo.complete_identification.undeclared_france_connect',
        name: expected[:name].presence || I18n.t('interactors.demo.complete_identification.unnamed_france_connect')))
    end

    # Present, and equal in constant time: the two values that tie a return to
    # its departure are compared the same way, and an absent expectation never
    # matches.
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

    # The one use the pseudonym is put to: the two documents must speak of the
    # same person. It is never shown, and never stands in for an identifier.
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

    # Journalised as much as shown: several of these refusals name a security
    # anomaly — a `state` answering no departure, two documents that do not
    # speak of the same person — and the operator's flash cannot be read back
    # after the fact.
    def refuse(reason)
      Rails.logger.warn(LogLine.t('interactors.demo.complete_identification.refused', reason: LogLine.one_line(reason)))

      fail_with_error(:identification_refused, errors: [reason])
    end

    # No one failed to identify, and the caller may say so rather than count it
    # as a refusal. An answer FranceConnect+ gave — a 4xx, motivated or not — is
    # a refusal.
    def unreachable(reason)
      Rails.logger.error(LogLine.t('interactors.demo.complete_identification.unreachable', reason: LogLine.one_line(reason)))
      context.unreachable = true

      fail_with_error(:identification_refused, errors: [reason])
    end

    def down?(error) = UNREACHABLE.any? { |family| error.is_a?(family) || error.cause.is_a?(family) }
  end
end
