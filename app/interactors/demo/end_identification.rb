module Demo
  # Ends the session of the FranceConnect+ that attested the identity — the one
  # the caller hands over, and never the other — the other half of
  # `StartIdentification`: it draws the `state` the return will be checked
  # against, and builds the `/session/end` address the browser is sent to.
  #
  # It draws and does not store, for the reason its sibling gives: a session is
  # the controller's to touch.
  #
  # Failing here does not fail the sign-out. The identity is forgotten either
  # way — its callers forget it first — and FranceConnect+ closes its own
  # session on inactivity; holding on to an identity because the portal is
  # unreachable would trade a session left open elsewhere for one left open
  # here.
  class EndIdentification < ApplicationInteractor
    def call
      state = SecureRandom.hex(StartIdentification::RANDOM_BYTES)

      context.end_session_url = client.end_session_url(id_token_hint: context.identity.id_token, state:)
      context.state = state
    rescue FranceConnectError, Faraday::Error => e
      Rails.logger.warn(LogLine.t('interactors.demo.end_identification.unreachable', error: e.message))

      fail_with_error(:identification_refused, errors: [e.message])
    end

    private

    def client
      context.client ||= FranceConnectClient.new(instance: context.instance,
        post_logout_redirect_uri: PublicAddress.demo_france_connect_sign_out)
    end
  end
end
