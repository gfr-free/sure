class CreateSavedFilters < ActiveRecord::Migration[8.1]
  def change
    create_table :saved_filters, id: :uuid do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.string :name, null: false
      t.jsonb :filters, null: false, default: {}
      t.string :date_range, null: false, default: "none"
      t.timestamps
    end

    add_index :saved_filters, "user_id, lower(name)", unique: true, name: "index_saved_filters_on_user_id_and_lower_name"
  end
end
