# Resolves the host of an address a service provider declared, and says whether
# the server may call it: only if every address the name yields is public
# (`SpecialAddressRegistry`). One internal address among them is enough to
# refuse, since a call could reach it.
#
# `connect` is the only way a client calls such a host: resolved once, the call
# then pinned to an address verified (`Net::HTTP#ipaddr=`), the next one tried
# where it does not answer, as `Net::HTTP` tries each address of a name:
# checking a name and letting the connection resolve it again leaves the second
# answer unchecked — the DNS rebinding OWASP describes
# <https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html#application-layer_1>.
# `Net::HTTP` still sends the name in SNI and checks the certificate against it.
#
# Through `getaddrinfo`, the resolver `Net::HTTP` itself would use, so that no
# spelling of a host — `2130706433` for `127.0.0.1` — reads otherwise to the
# check than to the connection.
class PublicHost
  def self.addresses(host) = Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map(&:ip_address).uniq

  # At registration: a name that does not resolve is not refused.
  def internal?(url)
    any_internal?(self.class.addresses(URI.parse(url).hostname))
  rescue SocketError
    false
  end

  # What the block answers for the first verified address that lets it connect,
  # the connection it receives pinned to that address; the last failure if none
  # does. `refusal` is the key of the message an internal host raises, written
  # for whoever reads the failure. `middleware` receives the builder before the
  # pinned adapter is set. `unresolved` receives the failure of a name that does
  # not resolve and how many came before it, and says whether to resolve it
  # again. With `verify: false`, nothing is resolved nor pinned.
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

  # Worded as `Net::HTTP` words the same failure, so that a name that does not
  # resolve reads alike whether the check or the connection met it.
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
