class RemoveUnusedColumns < ActiveRecord::Migration[8.1]
  def change
    remove_column :sessions, :subscribed_at, :datetime
    remove_column :families, :early_access, :boolean, default: false
    remove_column :families, :data_enrichment_enabled, :boolean, default: false
    remove_column :import_rows, :category_classification, :string
    remove_column :enable_banking_items, :aspsp_id, :string

    remove_index :questrade_accounts, :questrade_authorization_id,
      name: "index_questrade_accounts_on_questrade_authorization_id", if_exists: true
    remove_column :questrade_accounts, :questrade_authorization_id, :string

    # Never created by a migration: it reached db/schema.rb from a local database,
    # so only databases built with db:schema:load have it.
    remove_column :accounts, :account_providers_count, :integer, default: 0, null: false, if_exists: true
  end
end
