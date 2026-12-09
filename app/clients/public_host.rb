# Resolves the host of an address a service provider declared, and says whether
# the server may call it: only if every address the name yields is public
# (`SpecialAddressRegistry`). One internal address among them is enough to
# refuse, since a call could reach it.
#
# Resolved once, and the call then pinned to an address verified
# (`Net::HTTP#ipaddr=`), the next one tried where it does not answer, as
# `Net::HTTP` tries each address of a name: checking a name and letting the
# connection resolve it again leaves the second answer unchecked — the DNS rebinding OWASP describes
# <https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html#application-layer_1>.
# `Net::HTTP` still sends the name in SNI and checks the certificate against it.
#
# Through `getaddrinfo`, the resolver `Net::HTTP` itself would use, so that no
# spelling of a host — `2130706433` for `127.0.0.1` — reads otherwise to the
# check than to the connection.
class PublicHost
  def self.addresses(host) = Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map(&:ip_address).uniq

  # What the block answers for the first address that lets it connect; the
  # last failure if none does.
  def self.first_answering(addresses)
    addresses.each_with_index do |address, index|
      return yield(address)
    rescue Faraday::ConnectionFailed
      raise if index == addresses.size - 1
    end
  end

  # At registration: a name that does not resolve is not refused.
  def internal?(url)
    any_internal?(self.class.addresses(URI.parse(url).hostname))
  rescue SocketError
    false
  end

  # At the call: the addresses to connect to, in the order the resolver gave
  # them. `refusal` is the key of the message an internal host raises, written
  # for whoever reads the failure.
  def verified_addresses(url, refusal:)
    uri = URI.parse(url)
    addresses = resolve(uri)
    raise InternalHostError, I18n.t(refusal, host: uri.hostname) if any_internal?(addresses)

    addresses
  end

  private

  def any_internal?(addresses) = addresses.any? { |address| SpecialAddressRegistry.internal?(address) }

  # Worded as `Net::HTTP` words the same failure, so that a name that does not
  # resolve reads alike whether the check or the connection met it.
  def resolve(uri)
    self.class.addresses(uri.hostname)
  rescue SocketError => e
    raise Faraday::ConnectionFailed, "Failed to open TCP connection to #{uri.hostname}:#{uri.port} (#{e.message})"
  end
end
