class AddWebsiteLookupToMerchants < ActiveRecord::Migration[8.1]
  def change
    add_column :merchants, :website_lookup_attempted_at, :datetime
    add_column :merchants, :website_lookup_status, :string
  end
end
