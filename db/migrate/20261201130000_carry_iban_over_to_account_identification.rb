# Production only. The IBAN chain now stores an account's identification the
# ISO 20022 way (account_identifier with its scheme) and keeps a
# counterparty's last four characters with their scheme. Production ran the
# earlier version: account IBANs sit in accounts.iban, and the counterparty's
# last four in counterparty_iban_last4 / counterparty_reference_last4. The
# migration that adds the new counterparty columns already ran there with its
# earlier content, so add them here and carry the values over. The old
# columns stay untouched, so nothing is lost.
class CarryIbanOverToAccountIdentification < ActiveRecord::Migration[8.1]
  class LegacyAccount < ActiveRecord::Base
    self.table_name = "accounts"

    if ActiveRecordEncryptionConfig.ready?
      encrypts :iban
      encrypts :account_identifier
    end
  end

  def up
    add_column :transactions, :counterparty_identifier_scheme, :string, if_not_exists: true
    add_column :transactions, :counterparty_identifier_last4, :string, if_not_exists: true

    carry_over_account_ibans if column_exists?(:accounts, :iban) && column_exists?(:accounts, :account_identifier)
    carry_over_counterparty_last4 if column_exists?(:transactions, :counterparty_iban_last4)
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private
    def carry_over_account_ibans
      LegacyAccount.reset_column_information
      LegacyAccount.where.not(iban: nil).where(account_identifier: nil).find_each do |account|
        iban = read_legacy_iban(account).to_s.gsub(/[^a-zA-Z0-9]/, "").upcase.presence
        next if iban.nil?

        account.update_columns(account_identifier: iban, account_identifier_scheme: "IBAN")
      end
    end

    # An IBAN, or else the account reference the earlier version kept for a
    # counterparty without one (no scheme known, so OTHER).
    def carry_over_counterparty_last4
      execute <<~SQL
        UPDATE transactions
        SET counterparty_identifier_last4 = counterparty_iban_last4,
            counterparty_identifier_scheme = 'IBAN'
        WHERE counterparty_identifier_last4 IS NULL AND counterparty_iban_last4 IS NOT NULL
      SQL
      return unless column_exists?(:transactions, :counterparty_reference_last4)

      execute <<~SQL
        UPDATE transactions
        SET counterparty_identifier_last4 = counterparty_reference_last4,
            counterparty_identifier_scheme = 'OTHER'
        WHERE counterparty_identifier_last4 IS NULL AND counterparty_reference_last4 IS NOT NULL
      SQL
    end

    # A value that no longer decrypts (rotated keys) is left for the next
    # sync to fill from the bank again.
    def read_legacy_iban(account)
      account.iban
    rescue ActiveRecord::Encryption::Errors::Decryption
      nil
    end
end
