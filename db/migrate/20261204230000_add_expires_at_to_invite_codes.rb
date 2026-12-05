class AddExpiresAtToInviteCodes < ActiveRecord::Migration[8.1]
  # The default gives codes created before expiry existed the standard
  # validity window from the moment this runs, so none lapse the instant the
  # change ships. It also covers rows inserted by app processes that still run
  # the previous code during a deploy. New codes get their expiry from
  # InviteCode::VALIDITY.
  def change
    add_column :invite_codes, :expires_at, :datetime, null: false,
      default: -> { "(CURRENT_TIMESTAMP + 'P7D'::interval)" }
  end
end
