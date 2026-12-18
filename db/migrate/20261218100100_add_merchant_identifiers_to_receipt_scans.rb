class AddMerchantIdentifiersToReceiptScans < ActiveRecord::Migration[8.1]
  def change
    # Digests of what identifies a receipt's till or payee (ReceiptScan::QrParser), so a later
    # receipt from there gets the merchant of an earlier one.
    add_column :receipt_scans, :merchant_identifiers, :jsonb, null: false, default: []
    add_index :receipt_scans, :merchant_identifiers, using: :gin
  end
end
