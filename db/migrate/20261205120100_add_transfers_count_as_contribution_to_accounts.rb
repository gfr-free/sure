class AddTransfersCountAsContributionToAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :transfers_count_as_contribution, :boolean, default: true, null: false
  end
end
