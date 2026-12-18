class AddLocalReadingToReceiptScans < ActiveRecord::Migration[8.1]
  def change
    # What was read without AI while the AI reads the receipt, applied when the AI can't.
    add_column :receipt_scans, :local_reading, :jsonb
  end
end
