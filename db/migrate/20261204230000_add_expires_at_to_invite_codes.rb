class AddExpiresAtToInviteCodes < ActiveRecord::Migration[8.1]
  def up
    add_column :invite_codes, :expires_at, :datetime

    # Codes created before expiry existed get the standard validity window
    # from the moment this runs, so none lapse the instant the change ships.
    execute <<~SQL.squish
      UPDATE invite_codes SET expires_at = CURRENT_TIMESTAMP + INTERVAL '7 days' WHERE expires_at IS NULL
    SQL

    change_column_null :invite_codes, :expires_at, false
  end

  def down
    remove_column :invite_codes, :expires_at
  end
end
