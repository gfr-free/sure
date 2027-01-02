class AddMergedIntoToFamilyMerchantAssociations < ActiveRecord::Migration[8.1]
  def change
    add_reference :family_merchant_associations, :merged_into,
                  type: :uuid,
                  foreign_key: { to_table: :merchants, on_delete: :nullify }
  end
end
