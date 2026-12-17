require "test_helper"

class InvitationTest < ActiveSupport::TestCase
  setup do
    @invitation = invitations(:one)
    @family = @invitation.family
    @inviter = @invitation.inviter
  end

  test "cannot invite the inviter's own email" do
    invitation = @family.invitations.build(email: @inviter.email.upcase, role: "member", inviter: @inviter)

    assert_not invitation.valid?
    assert invitation.errors.of_kind?(:email, :own_email)
  end

  test "cannot create invitation when email has pending invitation from another family" do
    other_family = families(:empty)
    other_inviter = users(:empty)
    other_inviter.update_columns(family_id: other_family.id, role: "admin")

    email = "cross-family-test@example.com"

    # Create a pending invitation in the first family
    @family.invitations.create!(email: email, role: "member", inviter: @inviter)

    # Attempting to create a pending invitation in a different family should fail
    invitation = other_family.invitations.build(email: email, role: "member", inviter: other_inviter)
    assert_not invitation.valid?
    assert_includes invitation.errors[:email], "already has a pending invitation from another family"
  end

  test "can create invitation when existing invitation from another family is accepted" do
    other_family = families(:empty)
    other_inviter = users(:empty)
    other_inviter.update_columns(family_id: other_family.id, role: "admin")

    email = "cross-family-accepted@example.com"

    # Create an accepted invitation in the first family
    accepted_invitation = @family.invitations.create!(email: email, role: "member", inviter: @inviter)
    accepted_invitation.update!(accepted_at: Time.current)

    # Should be able to create a pending invitation in a different family
    invitation = other_family.invitations.build(email: email, role: "member", inviter: other_inviter)
    assert invitation.valid?
  end

  test "can create invitation when existing invitation from another family is expired" do
    other_family = families(:empty)
    other_inviter = users(:empty)
    other_inviter.update_columns(family_id: other_family.id, role: "admin")

    email = "cross-family-expired@example.com"

    # Create an expired invitation in the first family
    expired_invitation = @family.invitations.create!(email: email, role: "member", inviter: @inviter)
    expired_invitation.update_columns(expires_at: 1.day.ago)

    # Should be able to create a pending invitation in a different family
    invitation = other_family.invitations.build(email: email, role: "member", inviter: other_inviter)
    assert invitation.valid?
  end

  test "re-inviting an email with an expired unaccepted invitation replaces it without raising" do
    email = "expired-reinvite@example.com"

    expired = @family.invitations.create!(email: email, role: "member", inviter: @inviter)
    expired.update_column(:expires_at, 1.day.ago)

    invitation = nil
    assert_nothing_raised do
      invitation = @family.invitations.create!(email: email, role: "admin", inviter: @inviter)
    end

    assert invitation.pending?
    assert_not Invitation.exists?(expired.id), "stale expired invitation should be removed"
    assert_equal 1, @family.invitations.where(email: email).count
  end

  test "re-invite does not remove a still-pending duplicate (validation blocks first)" do
    email = "still-pending@example.com"
    pending = @family.invitations.create!(email: email, role: "member", inviter: @inviter)

    duplicate = @family.invitations.build(email: email, role: "admin", inviter: @inviter)
    assert_not duplicate.valid?

    assert Invitation.exists?(pending.id), "an unexpired pending invitation must be preserved"
  end

  test "can create invitation in same family (uniqueness scoped to family)" do
    email = "same-family-test@example.com"

    # Create a pending invitation in the family
    @family.invitations.create!(email: email, role: "member", inviter: @inviter)

    # Attempting to create another in the same family should fail due to the existing scope validation
    invitation = @family.invitations.build(email: email, role: "admin", inviter: @inviter)
    assert_not invitation.valid?
    assert_includes invitation.errors[:email], "has already been invited to this family"
  end

  test "an email that already belongs to an account can be invited like any other" do
    invitation = @family.invitations.build(email: users(:empty).email, role: "member", inviter: @inviter)

    assert invitation.valid?
  end

  test "only an admin can create an invitation" do
    invitation = @family.invitations.build(email: "new-person@example.com", role: "member", inviter: users(:family_member))

    assert_not invitation.valid?
    assert invitation.errors.of_kind?(:inviter, :invalid)
  end

  test "a pending invitation from an active admin is acceptable" do
    assert @invitation.acceptable?
  end

  test "an invitation is not acceptable once it expired or was accepted" do
    @invitation.update_columns(expires_at: 1.minute.ago)
    assert_not @invitation.reload.acceptable?

    @invitation.update_columns(expires_at: 1.day.from_now, accepted_at: Time.current)
    assert_not @invitation.reload.acceptable?
  end

  # Role changes can bypass callbacks (update_columns, update_all), so the
  # check at acceptance must hold on its own.
  test "an invitation is not acceptable once the inviter lost admin rights" do
    @inviter.update_columns(role: "member")
    assert_not @invitation.reload.acceptable?
  end

  test "an invitation is not acceptable once the inviter was deactivated or left the family" do
    @inviter.update_columns(active: false)
    assert_not @invitation.reload.acceptable?

    @inviter.update_columns(active: true, family_id: families(:empty).id)
    assert_not @invitation.reload.acceptable?
  end

  test "demoting an admin withdraws their pending invitations but keeps accepted ones" do
    accepted = @family.invitations.create!(email: "accepted-before@example.com", role: "member", inviter: @inviter)
    accepted.update_columns(accepted_at: 1.day.ago)
    other_pending = invitations(:two)

    @inviter.update!(role: "member")

    assert_not Invitation.exists?(@invitation.id)
    assert_not Invitation.exists?(other_pending.id)
    assert Invitation.exists?(accepted.id)
  end

  test "changes that keep admin rights leave pending invitations alone" do
    @inviter.update!(first_name: "Renamed")
    @inviter.update!(role: "super_admin")

    assert Invitation.exists?(@invitation.id)
  end

  test "accept! marks an acceptable invitation accepted" do
    assert @invitation.accept!
    assert_not_nil @invitation.reload.accepted_at
  end

  # The signup looks the invitation up before its transaction; accept! must
  # re-check, or a demotion committed in between would be bypassed.
  test "accept! refuses an invitation that lapsed after it was looked up" do
    @inviter.update_columns(role: "member")

    assert_not @invitation.accept!
    assert_nil @invitation.reload.accepted_at
  end

  test "accept! refuses an invitation that was withdrawn after it was looked up" do
    Invitation.where(id: @invitation.id).delete_all

    assert_not @invitation.accept!
  end

  test "emailable? is true when managed without checking SMTP" do
    ConfigurationHealth.expects(:new).never

    assert Invitation.emailable?(self_hosted: false)
  end

  test "emailable? is true when self-hosted with SMTP configured" do
    stub_smtp_status(:configured)

    assert Invitation.emailable?(self_hosted: true)
  end

  test "emailable? is false when self-hosted without fully configured SMTP" do
    %i[not_configured incomplete not_checked disabled].each do |status|
      stub_smtp_status(status)

      assert_not Invitation.emailable?(self_hosted: true), "expected #{status} not to send"
    end
  end

  private

    def stub_smtp_status(status)
      ConfigurationHealth.any_instance.stubs(:smtp).returns(stub(status: status))
    end
end
