require "test_helper"

# Shared checks for an on-chain adapter test that sets @adapter.
module OnchainAdapterInterfaceTest
  extend ActiveSupport::Testing::Declarative

  test "fetch_snapshot refuses a malformed address before any request" do
    assert_raises Onchain::Chains::Error do
      @adapter.fetch_snapshot("not-an-address")
    end
  end
end
