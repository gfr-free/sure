class AddSaveUpToRecurringTransactions < ActiveRecord::Migration[8.1]
  def change
    add_column :recurring_transactions, :save_up, :boolean, default: false, null: false
    # The part of a budget line's allocation that a save-up bill put there, so
    # Sure can adjust its own share next month without touching what the user
    # budgeted on top of it.
    add_column :budget_categories, :save_up_amount, :decimal, precision: 19, scale: 4, default: 0, null: false
  end
end
