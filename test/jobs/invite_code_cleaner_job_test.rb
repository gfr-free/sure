require "test_helper"

class InviteCodeCleanerJobTest < ActiveSupport::TestCase
  test "deletes expired invite codes and spares active ones" do
    active = InviteCode.create!
    expired = InviteCode.create!(expires_at: 1.minute.ago)

    InviteCodeCleanerJob.perform_now

    assert InviteCode.exists?(active.id)
    assert_not InviteCode.exists?(expired.id)
  end
end
