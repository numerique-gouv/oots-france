# `force` is what keeps the cache from breaking key rotation: the verifier calls
# back with it when the `kid` a token names is absent from the set we hold,
# which would otherwise refuse a freshly published key until expiry. For a
# provider's token, that call comes before any signature is checked, so anyone
# who can send a token naming a registered requester could otherwise have its
# keys read on every request: a forced reading happens once a minute per
# address at most, whether it succeeds or not.
#
# Any named agent of a provider can change the address of its keys, so whatever
# the address, the reading is abandoned past `MAX_KEY_SET_SIZE` or `TIMEOUT`.
class JwksFetcher
  CACHE_DURATION = 5.minutes
  FORCED_REFRESH_INTERVAL = 1.minute
  TIMEOUT = 10

  # No specification sizes a key set: a few kilobytes are usual, and this
  # admits dozens of keys with their certificate chains.
  MAX_KEY_SET_SIZE = 1_000_000

  # How long an expired set is still served while one request reads it again,
  # above the twenty seconds a reading can last: the requests arriving at the
  # expiry would otherwise each read it, and take every thread of the server
  # when the keys are its own (OOTS-426 RG24).
  RACE_CONDITION_TTL = 30.seconds

  MIDDLEWARE = lambda { |builder|
    builder.response :raise_error
    builder.use RefuseRedirection
  }

  def call(url, force: false, public_hosts_only: false)
    JWT::JWK::Set.new(fetch(url, force:, public_hosts_only:))
  end

  def refresh(url, public_hosts_only: false)
    set = read(url, public_hosts_only)
    Rails.cache.write(cache_key(url), set, expires_in: CACHE_DURATION, race_condition_ttl: RACE_CONDITION_TTL)
  end

  private

  def cache_key(url) = "jwks/#{url}"

  def fetch(url, force:, public_hosts_only:)
    force &&= claim_forced_refresh(url)
    Rails.cache.fetch(cache_key(url), expires_in: CACHE_DURATION, race_condition_ttl: RACE_CONDITION_TTL, force:) do
      read(url, public_hosts_only)
    end
  end

  # Parsed before anything is cached, so that a body that is not JSON raises
  # rather than being served for five minutes.
  def read(url, public_hosts_only)
    reading = BoundedReading.new(limit: MAX_KEY_SET_SIZE, timeout: TIMEOUT, clock: -> { monotonic },
      successes_only: true) { |reason, limit| abandon!(reason, limit:) }
    body = PublicHost.new.connect(url, refusal: 'clients.jwks_fetcher.internal_host', timeout: TIMEOUT,
      verify: public_hosts_only, middleware: MIDDLEWARE) { |connection| reading.read(connection, url).last }
    JSON.parse(body)
  end

  def abandon!(reason, **) = raise(AbandonedReadingError, I18n.t("clients.jwks_fetcher.#{reason}", **))

  def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  # Read before written, rather than `unless_exist`: the production FileStore
  # tests only that the file exists, so an expired marker would refuse every
  # forced reading after the first.
  def claim_forced_refresh(url)
    marker = "jwks/forced/#{url}"
    return false if Rails.cache.exist?(marker)

    Rails.cache.write(marker, true, expires_in: FORCED_REFRESH_INTERVAL)
  end
end
