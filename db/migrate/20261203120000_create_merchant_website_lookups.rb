class CreateMerchantWebsiteLookups < ActiveRecord::Migration[8.1]
  def change
    create_table :merchant_website_lookups, id: :uuid do |t|
      t.references :family, null: false, foreign_key: { on_delete: :cascade }, type: :uuid, index: false
      t.references :merchant, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.string :status, null: false
      t.datetime :attempted_at, null: false

      t.timestamps
    end

    add_index :merchant_website_lookups, [ :family_id, :merchant_id ], unique: true
  end
end
