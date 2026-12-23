# One internal address among those a name yields is enough to refuse, since a
# call could reach it.
#
# The call is pinned to an address verified (`Net::HTTP#ipaddr=`): checking a
# name and letting the connection resolve it again leaves the second answer
# unchecked — the DNS rebinding OWASP describes
# <https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html#application-layer_1>.
# `Net::HTTP` still sends the name in SNI and checks the certificate against it.
#
# Through `getaddrinfo`, the resolver `Net::HTTP` itself would use, so that no
# spelling of a host — `2130706433` for `127.0.0.1` — reads otherwise to the
# check than to the connection.
class PublicHost
  def self.addresses(host) = Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map(&:ip_address).uniq

  def internal?(url)
    any_internal?(self.class.addresses(URI.parse(url).hostname))
  rescue SocketError
    false
  end

  def connect(url, refusal:, timeout:, verify: true, middleware: nil, unresolved: nil)
    addresses = verify ? verified_addresses(URI.parse(url), refusal, unresolved) : [nil]
    first_answering(addresses) { |address| yield connection(address, timeout, middleware) }
  end

  private

  def verified_addresses(uri, refusal, unresolved)
    addresses = resolve(uri, unresolved)
    raise InternalHostError, I18n.t(refusal, host: uri.hostname) if any_internal?(addresses)

    addresses
  end

  def any_internal?(addresses) = addresses.any? { |address| SpecialAddressRegistry.internal?(address) }

  def resolve(uri, unresolved, failures = 0)
    self.class.addresses(uri.hostname)
  rescue SocketError => e
    failure = Faraday::ConnectionFailed.new("Failed to open TCP connection to #{uri.hostname}:#{uri.port} (#{e.message})")
    raise failure unless unresolved&.call(failure, failures)

    resolve(uri, unresolved, failures + 1)
  end

  def first_answering(addresses)
    addresses.each_with_index do |address, index|
      return yield(address)
    rescue Faraday::ConnectionFailed
      raise if index == addresses.size - 1
    end
  end

  def connection(address, timeout, middleware)
    Faraday.new(request: { open_timeout: timeout, timeout: }) do |builder|
      middleware&.call(builder)
      builder.adapter(:net_http) { |http| http.ipaddr = address }
    end
  end
end
