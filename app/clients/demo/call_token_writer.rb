module Demo
  # Signs the call token the demonstration procedure reads the state of its
  # exchange under, which `CallToken` opens at the other end: a JWS signed with
  # the key the procedure already signs its beneficiary token with, and
  # narrowed to the one exchange it reads — the narrowest token the contract
  # admits exposes the least.
  class CallTokenWriter
    SIGNATURE = CallToken::SIGNATURE.sole

    # The longest `CallToken` admits: the token is signed for the reading that
    # follows at once.
    VALIDITY = CallToken::LONGEST_VALIDITY

    def initialize(clock: Clock.new)
      @clock = clock
    end

    # `requester_id` is the SIRET of the entrance the procedure asked under, the
    # `iss` the contract finds its keys by.
    #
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
