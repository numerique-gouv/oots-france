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
class JwksFetcher
  CACHE_DURATION = 5.minutes
  FORCED_REFRESH_INTERVAL = 1.minute
  TIMEOUT = 10

  def call(url, force: false)
    JWT::JWK::Set.new(JSON.parse(fetch(url, force:)))
  end

  private

  def fetch(url, force:)
    force &&= claim_forced_refresh(url)
    Rails.cache.fetch("jwks/#{url}", expires_in: CACHE_DURATION, force:) do
      connection.get(url).body
    end
  end

  def connection
    Faraday.new(request: { open_timeout: TIMEOUT, timeout: TIMEOUT }) { |builder| builder.response :raise_error }
  end

  # Read before written, rather than `unless_exist`: the production FileStore
  # tests only that the file exists, so an expired marker would refuse every
  # forced reading after the first.
  def claim_forced_refresh(url)
    marker = "jwks/forced/#{url}"
    return false if Rails.cache.exist?(marker)

    Rails.cache.write(marker, true, expires_in: FORCED_REFRESH_INTERVAL)
  end
end
