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
class JwksFetcher
  CACHE_DURATION = 5.minutes
  FORCED_REFRESH_INTERVAL = 1.minute
  TIMEOUT = 10

  def call(url, force: false, public_hosts_only: false)
    JWT::JWK::Set.new(fetch(url, force:, public_hosts_only:))
  end

  private

  # Parsed inside the block, so that a body that is not JSON raises before
  # anything is cached rather than being served for five minutes.
  def fetch(url, force:, public_hosts_only:)
    force &&= claim_forced_refresh(url)
    Rails.cache.fetch("jwks/#{url}", expires_in: CACHE_DURATION, force:) do
      JSON.parse(PublicHost.first_answering(addresses(url, public_hosts_only)) { |address| connection(address).get(url) }.body)
    end
  end

  def addresses(url, public_hosts_only)
    return [nil] unless public_hosts_only

    PublicHost.new.verified_addresses(url, refusal: 'clients.jwks_fetcher.internal_host')
  end

  def connection(address)
    Faraday.new(request: { open_timeout: TIMEOUT, timeout: TIMEOUT }) do |builder|
      builder.response :raise_error
      builder.use RefuseRedirection
      builder.adapter(:net_http) { |http| http.ipaddr = address }
    end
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
