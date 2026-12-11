class InviteCodeCleanerJob < ApplicationJob
  queue_as :scheduled

  def perform
    deleted_count = InviteCode.clean

    Rails.logger.info("InviteCodeCleanerJob: Deleted #{deleted_count} expired invite codes") if deleted_count > 0
  end
end
