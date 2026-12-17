require "ipaddr"

# Shortens an IP address to the network it belongs to, in CIDR notation, for
# display. IPv4 keeps the first 24 bits and IPv6 the first 48 bits: enough
# for a person to tell "my home network" from "somewhere else", without
# showing the full address of the device. IPv4-mapped IPv6 addresses are
# shown as IPv4.
module IpAddressMask
  IPV4_PREFIX = 24
  IPV6_PREFIX = 48

  def self.call(ip_address)
    return nil if ip_address.blank?

    address = IPAddr.new(ip_address.to_s.strip)
    address = address.native if address.ipv4_mapped?
    prefix = address.ipv4? ? IPV4_PREFIX : IPV6_PREFIX

    "#{address.mask(prefix)}/#{prefix}"
  rescue IPAddr::Error
    nil
  end
end
