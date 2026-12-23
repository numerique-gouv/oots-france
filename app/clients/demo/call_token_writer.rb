module Demo
  class CallTokenWriter
    SIGNATURE = CallToken::SIGNATURE.sole

    VALIDITY = CallToken::LONGEST_VALIDITY

    def initialize(clock: Clock.new)
      @clock = clock
    end

    # The `kid` comes from `PublicKeySet` and not from the JWT gem, for the
    # reason `BeneficiaryTokenWriter#signed` gives.
    def call(exchange_id, requester_id:)
      jwk = Settings.demo_signing_key_jwk

      JWT.encode(claims(exchange_id, requester_id), JWT::JWK.new(jwk).signing_key, SIGNATURE,
        kid: PublicKeySet.new(jwk).kid)
    end

    private

    attr_reader :clock

    def claims(exchange_id, requester_id)
      { 'iss' => requester_id, 'aud' => Settings.oots_france_url, 'exp' => clock.now.to_i + VALIDITY.to_i,
        'exchange' => exchange_id }
    end
  end
end
