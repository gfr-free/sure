require "test_helper"

class IpAddressMaskTest < ActiveSupport::TestCase
  test "keeps the first 24 bits of an IPv4 address" do
    assert_equal "203.0.113.0/24", IpAddressMask.call("203.0.113.42")
  end

  test "keeps the first 48 bits of an IPv6 address" do
    assert_equal "2001:db8:85a3::/48", IpAddressMask.call("2001:db8:85a3:8d3:1319:8a2e:370:7348")
  end

  test "shows IPv4-mapped IPv6 addresses as IPv4" do
    assert_equal "198.51.100.0/24", IpAddressMask.call("::ffff:198.51.100.7")
  end

  test "returns nil for blank or invalid values" do
    assert_nil IpAddressMask.call(nil)
    assert_nil IpAddressMask.call("")
    assert_nil IpAddressMask.call("not an ip")
  end
end
