# Fetches the public keys a correspondent publishes, so the signature of what it
# signed can be checked: the beneficiary token and the call token a French
# service provider sends, the ID Token FranceConnect+ issues to the
# demonstration procedure, and the delivery that procedure receives from this
# deployment.
#
# Cached, because a token is opened on every request. `force` is what keeps that
# cache from breaking key rotation: the verifier calls back with it when the
# `kid` a token names is absent from the set we hold, which would otherwise
# refuse a freshly published key until expiry. For a provider's token, that
# call comes before any signature is checked, so anyone who can send a token
# naming a registered requester could otherwise have its keys read on every
# request: a forced reading happens once a minute per address at most, whether
# it succeeds or not.
#
# Addressed by URL and not by the correspondent that publishes it: the two
# callers get their endpoint differently — one from the `jwks_url` a requester
# declares, the other off a discovery document — and neither has to become an
# object this class knows.
#
# `public_hosts_only` is set by the requester of a registration, where this
# deployment runs over TLS: its host is then called only if public, and at the
# address verified (`PublicHost`). The addresses the environment declares are not
# checked.
#
# Any named agent of a provider can change the address of its keys, so whatever
# the address, the reading is abandoned past `MAX_KEY_SET_SIZE`, or at the first
# check once `TIMEOUT` has elapsed since it began, all addresses of the host
# together: the deadline is checked before each address and at each chunk,
# since the adapter's timeout bounds a silent wait, not a body sent drop by
# drop. The body of an answer that is not a success is not kept: `raise_error`
# and `RefuseRedirection` refuse it on its status alone.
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

  # Read again whatever the cache holds, and held anew: what keeps the sets
  # this deployment reads on itself from ever expiring (`KeySetWarmer`).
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
    deadline = monotonic + TIMEOUT
    body = PublicHost.new.connect(url, refusal: 'clients.jwks_fetcher.internal_host', timeout: TIMEOUT,
      verify: public_hosts_only, middleware: MIDDLEWARE) do |connection|
      ensure_within(deadline)
      received = +''
      connection.get(url) { |request| request.options.on_data = receiver(received, deadline) }
      received
    end
    JSON.parse(body)
  end

  def receiver(received, deadline)
    proc do |chunk, size, env|
      ensure_within(deadline)
      next unless env.status.between?(200, 299)

      abandon!(:too_large, limit: MAX_KEY_SET_SIZE) if size > MAX_KEY_SET_SIZE
      received << chunk
    end
  end

  def ensure_within(deadline)
    abandon!(:too_long, limit: TIMEOUT) if monotonic > deadline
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
