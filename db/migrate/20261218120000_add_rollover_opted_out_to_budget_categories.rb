class AddRolloverOptedOutToBudgetCategories < ActiveRecord::Migration[8.1]
  def change
    # Set when the user switches rollover off on a line that holds a save-up
    # share, so Budget::SaveUpAllocator does not switch it back on later.
    add_column :budget_categories, :rollover_opted_out, :boolean, default: false, null: false

    reversible do |dir|
      dir.up do
        # Until now the allocator only switched rollover on when a share first
        # landed, so a line that holds a share with rollover off was switched
        # off by the user.
        execute <<~SQL
          UPDATE budget_categories
          SET rollover_opted_out = TRUE
          WHERE save_up_amount <> 0 AND rollover_enabled = FALSE
        SQL

        # The share is now the floor of a line's allocation. A line the user
        # lowered below it before keeps only what fits; the allocator puts
        # the share back on its next refresh. Nothing to undo on the way down:
        # the share is derived state.
        execute <<~SQL
          UPDATE budget_categories
          SET save_up_amount = GREATEST(budgeted_spending, 0)
          WHERE save_up_amount > budgeted_spending
        SQL
      end
    end
  end
end
