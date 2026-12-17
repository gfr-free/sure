# The Bills nav item counts provisional auto-posts on every page; this keeps
# that lookup on the few flagged rows instead of the whole table.
class AddPendingReviewIndexToRecurringAllocations < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :recurring_allocations, :recurring_occurrence_id,
              where: "pending_review",
              name: "index_recurring_allocations_pending_review",
              algorithm: :concurrently
  end
end
