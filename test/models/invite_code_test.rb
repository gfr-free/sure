require "test_helper"

class InviteCodeTest < ActiveSupport::TestCase
  test "claim! destroys the invite token" do
    code = InviteCode.generate!

    assert_difference "InviteCode.count", -1 do
      InviteCode.claim! code
    end
  end

  test "claim! returns true if valid" do
    assert InviteCode.claim!(InviteCode.generate!)
  end

  test "claim! is falsy if invalid" do
    assert_not InviteCode.claim!("invalid")
  end

  test "claim! is falsy for a blank code" do
    assert_not InviteCode.claim!(nil)
    assert_not InviteCode.claim!("")
    assert_not InviteCode.claim!([ "abc" ])
  end

  test "claim! accepts a code typed in upper case" do
    assert InviteCode.claim!(InviteCode.generate!.upcase)
  end

  test "a code can only be claimed once" do
    code = InviteCode.generate!

    assert InviteCode.claim!(code)
    assert_not InviteCode.claim!(code)
  end

  # Two signups racing on one code both find the row before either deletes
  # it; only the one whose DELETE removes the row may pass.
  test "claim! fails when the code was spent after it was looked up" do
    code = InviteCode.generate!
    stale = InviteCode.find_by(token: code)
    InviteCode.where(token: code).delete_all
    InviteCode.stubs(:find_by).returns(stale)

    assert_not InviteCode.claim!(code)
  end

  test "generate! creates a new invite and returns its token" do
    assert_difference "InviteCode.count", +1 do
      assert_equal InviteCode.generate!, InviteCode.last.token
    end
  end
end
