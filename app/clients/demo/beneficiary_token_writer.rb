module Demo
  # Seals the beneficiary token the demonstration procedure sends, which
  # `BeneficiaryToken` opens at the other end: a JWT **signed by the procedure**,
  # wrapped in a JWE **encrypted for OOTS-France**.
  #
  # The claim names are those of the contract `docs/openapi.yml` describes
  # between a French procedure and this component, and no TDD chapter governs
  # them. What travels is what the authentication attested and nothing else: the
  # four mandatory claims, then the three FranceConnect+ returns only sometimes.
  # Never the `sub`, which is a pseudonym of the portal's own, per service
  # provider, and names no person outside it. Beside them, the four that make
  # the token usable once: who issues it, for whom, until when, and under which
  # name; and, where the token route sets one, the `reference` the contract
  # hands back with the state of the exchange. One claim belongs to the
  # demonstration alone: `fakeFranceConnect`, for an identity the fake
  # FranceConnect+ attested, which sends the browser back to the fake when the
  # preview space asks it to identify again.
  class BeneficiaryTokenWriter
    # The only signature `BeneficiaryToken::SIGNATURE` admits, hence a P-256 key
    # and not one of the RSA keys this deployment decrypts with.
    SIGNATURE = 'ES256'.freeze

    # The longest `BeneficiaryToken` admits: the token is sealed on the click
    # and spent on the call that follows.
    VALIDITY = BeneficiaryToken::LONGEST_VALIDITY

    def initialize(key_set_url:, key_fetcher: JwksFetcher.new, clock: Clock.new, uuid: UuidGenerator.new)
      @key_set_url = key_set_url
      @key_fetcher = key_fetcher
      @clock = clock
      @uuid = uuid
    end

    # `requester_id` is the SIRET of the entrance the procedure asks under, the
    # `iss` the contract finds its keys by; `reference`, the portal's own name
    # for its case, which the contract hands back with the state of the exchange.
    def call(identity, requester_id:, reference: nil)
      JWE.encrypt(signed(identity, requester_id, reference), encryption_key,
        alg: BeneficiaryToken::KEY_MANAGEMENT, enc: BeneficiaryToken::CONTENT_ENCRYPTION)
    end

    private

    attr_reader :key_set_url, :key_fetcher, :clock, :uuid

    # The `kid` comes from `PublicKeySet` and not from the JWT gem: the route
    # rewrites it to the RFC 7638 thumbprint, and a header naming the gem's own
    # hexadecimal one would match no key in the set the reader fetches.
    def signed(identity, requester_id, reference)
      jwk = Settings.demo_signing_key_jwk

      JWT.encode(claims(identity).merge(attested_by(identity), usable_once(requester_id), { 'reference' => reference }.compact),
        JWT::JWK.new(jwk).signing_key, SIGNATURE,
        kid: PublicKeySet.new(jwk).kid)
    end

    # `compact_blank` and not `compact`: what FranceConnect+ did not return
    # reaches here as nil, and what it returned empty says as little. Either
    # way the claim is absent rather than blank — `BeneficiaryToken` refuses a
    # blank `gender` outright, and would refuse a blank `placeOfBirth` on the
    # request the token becomes.
    def claims(identity)
      {
        'levelOfAssurance' => identity.level_of_assurance,
        'familyName' => identity.family_name,
        'givenName' => identity.given_name,
        'dateOfBirth' => identity.birthdate,
        'eidasIdentifier' => identity.eidas_identifier,
        'gender' => identity.gender,
        'placeOfBirth' => identity.place_of_birth,
      }.compact_blank
    end

    def attested_by(identity) = identity.attested_by_the_fake? ? { 'fakeFranceConnect' => true } : {}

    def usable_once(requester_id)
      { 'iss' => requester_id, 'aud' => Settings.oots_france_url, 'exp' => clock.now.to_i + VALIDITY.to_i,
        'jti' => uuid.next }
    end

    # Chosen by its `use` and not by its place: the route publishes the key the
    # delivery is signed with beside it (RFC 7517 §4.2).
    #
    # Read from the route rather than derived from `Settings.private_key_jwk`.
    # Reading it is what makes the demonstration exercise the publishing route;
    # deriving it would sidestep that route, and leave a broken one invisible.
    def encryption_key
      url = key_set_url

      read_key(url) || raise(UnusableKeySetError, I18n.t('clients.demo.beneficiary_token_writer.no_key', url:))
    end

    # Everything this body does is turn a document read from elsewhere into a key
    # object, so nothing of ours can be swallowed by rescuing broadly — and
    # broadly is the only way that holds. Enumerating what the gem raises here
    # was tried four times, each list read from its sources, and a fresh test
    # broke each one. What the four shapes of an unusable published set really
    # raise, reproduced against the JSON this deployment's own route serves:
    #
    #   a body that is no JSON at all      JSON::ParserError
    #   `kty` absent or unsupported        JWT::JWKError
    #   a coordinate in broken base64      JWT::Base64DecodeError
    #   a point that is not on the curve   OpenSSL::PKey::EC::Point::Error
    #
    # The first two are raised while the set is assembled, the last two only when
    # the key is built from it. And the trap no reading of the hierarchy gives:
    # `Base64DecodeError` is a **sister** of `JWT::JWKError` under
    # `JWT::DecodeError`, and `EC::Point::Error` a sister of
    # `OpenSSL::PKey::PKeyError` rather than its child — so catching either
    # parent still misses the other branch. A fifth list would be a fifth bet.
    #
    # `Faraday::Error` alone travels on: unreachable and unusable are two
    # different things to tell the user, and the caller already names the first.
    def read_key(url)
      key_fetcher.call(url).find { |key| key[:use] == PublicKeySet::ENCRYPTION }&.verify_key
    rescue Faraday::Error
      raise
    rescue StandardError => e
      raise UnusableKeySetError,
        I18n.t('clients.demo.beneficiary_token_writer.unreadable', url:, error: e.message)
    end
  end
end
