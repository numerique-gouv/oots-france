# Whether an IP address is internal: one the IANA special-purpose registries
# mark « Globally Reachable: False », or a multicast one. The registries are
# those of IPv4 and IPv6, read on 2026-12-08:
# <https://www.iana.org/assignments/iana-ipv4-special-registry/iana-ipv4-special-registry.xhtml>
# <https://www.iana.org/assignments/iana-ipv6-special-registry/iana-ipv6-special-registry.xhtml>
#
# The most specific block that holds the address decides, because the
# registries nest reachable exceptions inside unreachable blocks — `192.0.0.9`
# inside `192.0.0.0/24`, `2001:3::/32` inside `2001::/23` — and an unreachable
# exception inside a block they leave blank, `192.88.99.2` inside
# `192.88.99.0/24`. A block they mark `N/A`, or leave blank, decides nothing
# internal.
module SpecialAddressRegistry
  INTERNAL = :internal
  PUBLIC = :public

  BLOCKS = {
    '0.0.0.0/8' => INTERNAL,
    '10.0.0.0/8' => INTERNAL,
    '100.64.0.0/10' => INTERNAL,
    '127.0.0.0/8' => INTERNAL,
    '169.254.0.0/16' => INTERNAL,
    '172.16.0.0/12' => INTERNAL,
    '192.0.0.0/24' => INTERNAL,
    '192.0.0.9/32' => PUBLIC,
    '192.0.0.10/32' => PUBLIC,
    '192.0.2.0/24' => INTERNAL,
    '192.31.196.0/24' => PUBLIC,
    '192.52.193.0/24' => PUBLIC,
    '192.88.99.0/24' => PUBLIC,
    '192.88.99.2/32' => INTERNAL,
    '192.168.0.0/16' => INTERNAL,
    '192.175.48.0/24' => PUBLIC,
    '198.18.0.0/15' => INTERNAL,
    '198.51.100.0/24' => INTERNAL,
    '203.0.113.0/24' => INTERNAL,
    '224.0.0.0/4' => INTERNAL,
    '240.0.0.0/4' => INTERNAL,
    '::/128' => INTERNAL,
    '::1/128' => INTERNAL,
    '::ffff:0:0/96' => INTERNAL,
    '64:ff9b::/96' => PUBLIC,
    '64:ff9b:1::/48' => INTERNAL,
    '100::/64' => INTERNAL,
    '100:0:0:1::/64' => INTERNAL,
    '2001::/23' => INTERNAL,
    '2001::/32' => PUBLIC,
    '2001:1::1/128' => PUBLIC,
    '2001:1::2/128' => PUBLIC,
    '2001:1::3/128' => PUBLIC,
    '2001:2::/48' => INTERNAL,
    '2001:3::/32' => PUBLIC,
    '2001:4:112::/48' => PUBLIC,
    '2001:10::/28' => PUBLIC,
    '2001:20::/28' => PUBLIC,
    '2001:30::/28' => PUBLIC,
    '2001:db8::/32' => INTERNAL,
    '2002::/16' => PUBLIC,
    '2620:4f:8000::/48' => PUBLIC,
    '3fff::/20' => INTERNAL,
    '5f00::/16' => INTERNAL,
    'fc00::/7' => INTERNAL,
    'fe80::/10' => INTERNAL,
    'ff00::/8' => INTERNAL,
  }.map { |block, reach| [IPAddr.new(block), reach] }.sort_by { |block, _| -block.prefix }.freeze

  def self.internal?(address)
    ip = IPAddr.new(address.to_s)
    BLOCKS.find { |block, _| block.family == ip.family && block.include?(ip) }&.last == INTERNAL
  end
end
