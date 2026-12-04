# Invitation and invite-code tokens stay protected by Active Record encryption.
# These digest columns were added for hashing that was never implemented, so
# nothing ever wrote them.
class RemoveTokenDigestFromInvitationsAndInviteCodes < ActiveRecord::Migration[8.1]
  def change
    remove_index :invitations, :token_digest,
      name: "index_invitations_on_token_digest", unique: true, where: "(token_digest IS NOT NULL)", if_exists: true
    remove_column :invitations, :token_digest, :string

    remove_index :invite_codes, :token_digest,
      name: "index_invite_codes_on_token_digest", unique: true, where: "(token_digest IS NOT NULL)", if_exists: true
    remove_column :invite_codes, :token_digest, :string
  end
end
