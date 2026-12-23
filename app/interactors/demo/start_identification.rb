module Demo
  class StartIdentification < ApplicationInteractor
    # Sixteen bytes, so thirty-two hexadecimal characters. FranceConnect+
    # documents no minimum length for either parameter: this is above what any
    # implementation of the portal has been seen to require.
    RANDOM_BYTES = 16

    def call
      state = SecureRandom.hex(RANDOM_BYTES)
      nonce = SecureRandom.hex(RANDOM_BYTES)

      context.authorization_url = client.authorization_url(state:, nonce:)
      context.state = state
      context.nonce = nonce
    rescue FranceConnectError, Faraday::Error => e
      undiscoverable(e.message)
    end

    private

    def undiscoverable(error)
      Rails.logger.warn(LogLine.t('interactors.demo.start_identification.undiscoverable', error:))

      fail_with_error(:identification_refused,
        errors: [I18n.t('interactors.demo.start_identification.undiscoverable', error:)])
    end

    def client = context.client ||= FranceConnectClient.new(instance: context.instance, redirect_uri:)

    def redirect_uri = context.redirect_uri || PublicAddress.demo_france_connect_sign_in
  end
end
