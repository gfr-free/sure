# Brings every current and future budget of a family in line with its save-up
# bills after a bill changed, whichever way it changed (web, API, assistant).
# Retried on failure, so a share that could not be written is not left until
# someone opens that month again.
class SaveUpRefreshJob < ApplicationJob
  queue_as :medium_priority

  def perform(family)
    Budget::SaveUpAllocator.refresh_all!(family)
  end
end
