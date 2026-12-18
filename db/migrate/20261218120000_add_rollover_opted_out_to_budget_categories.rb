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
      end
    end
  end
end
