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

  test "generate! creates a new invite and returns its token" do
    assert_difference "InviteCode.count", +1 do
      assert_equal InviteCode.generate!, InviteCode.last.token
    end
  end

  test "generate! creates a 28-character Crockford Base32 code" do
    token = InviteCode.generate!

    assert_equal InviteCode::LENGTH, token.length
    assert_match(/\A[0-9abcdefghjkmnpqrstvwxyz]{28}\z/, token)
  end

  test "new codes are valid for 7 days" do
    travel_to Time.zone.local(2026, 12, 4, 12, 0, 0) do
      code = InviteCode.create!

      assert_equal Time.zone.local(2026, 12, 11, 12, 0, 0), code.expires_at
      assert_not code.expired?
    end
  end

  test "claim! rejects an expired code and keeps it" do
    code = InviteCode.create!

    travel InviteCode::VALIDITY + 1.second do
      assert_no_difference "InviteCode.count" do
        assert_not InviteCode.claim!(code.token)
      end
      assert code.reload.expired?
    end
  end

  test "claim! accepts a code until its last second" do
    code = InviteCode.create!

    travel_to code.expires_at - 1.second do
      assert InviteCode.claim!(code.token)
    end
  end

  test "claim! accepts the grouped, upper-case form shown in the list" do
    code = InviteCode.create!

    assert_match(/\A(?:[0-9A-Z]{4}-){6}[0-9A-Z]{4}\z/, code.display_token)
    assert InviteCode.claim!(" #{code.display_token} ")
    assert_not InviteCode.exists?(code.id)
  end

  test "claim! maps look-alike letters onto Crockford digits" do
    InviteCode.create!(token: "0123456789abcdefghjkmnpqrstv")

    assert InviteCode.claim!("OI23456789ABCDEFGHJKMNPQRSTV")
  end

  test "legacy 8-character hex codes still work" do
    code = InviteCode.create!(token: "deadbeef")

    assert_equal "DEAD-BEEF", code.display_token
    assert InviteCode.usable?("DEAD-BEEF")
    assert InviteCode.claim!("deadbeef")
  end

  test "usable? checks without consuming and rejects blank or expired codes" do
    code = InviteCode.create!

    assert InviteCode.usable?(code.display_token)
    assert InviteCode.exists?(code.id)
    assert_not InviteCode.usable?(nil)
    assert_not InviteCode.usable?(" - ")

    code.update!(expires_at: 1.minute.ago)
    assert_not InviteCode.usable?(code.token)
  end

  test "claim! ignores Unicode dashes and spaces that mail and chat apps insert" do
    InviteCode.create!(token: "abcd2345")

    assert InviteCode.claim!("ABCD\u2011\u00A02345\u200B")
  end

  test "tokens are stored normalized so a hand-set token can be claimed" do
    code = InviteCode.create!(token: "Welc-OME 2026")

    assert_equal "we1c0me2026", code.token
    assert InviteCode.claim!("WELC-OME-2026")
  end
end
