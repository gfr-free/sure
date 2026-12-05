# Production only. The IBAN chain now stores an account's identification the
# ISO 20022 way (account_identifier with its scheme) and keeps a
# counterparty's last four characters with their scheme. Production ran the
# earlier version: account and merchant IBANs sit in accounts.iban and
# merchants.iban, and the counterparty's last four in counterparty_iban_last4
# and counterparty_reference_last4. The migration that adds the new counterparty columns already ran there with its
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

  class LegacyMerchant < ActiveRecord::Base
    self.table_name = "merchants"
    self.inheritance_column = nil

    if ActiveRecordEncryptionConfig.ready?
      encrypts :iban
      encrypts :account_identifier
    end
  end

  def up
    add_column :transactions, :counterparty_identifier_scheme, :string, if_not_exists: true
    add_column :transactions, :counterparty_identifier_last4, :string, if_not_exists: true

    carry_over_ibans(LegacyAccount) if column_exists?(:accounts, :iban) && column_exists?(:accounts, :account_identifier)
    carry_over_ibans(LegacyMerchant) if column_exists?(:merchants, :iban) && column_exists?(:merchants, :account_identifier)
    carry_over_counterparty_last4 if column_exists?(:transactions, :counterparty_iban_last4)
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private
    def carry_over_ibans(model)
      model.reset_column_information
      model.where.not(iban: nil).where(account_identifier: nil).find_each do |record|
        iban = read_legacy_iban(record).to_s.gsub(/[^a-zA-Z0-9]/, "").upcase.presence
        # A legacy value that doesn't check out as an IBAN would fail the
        # account's validation on every later save and stop its sync. Leave
        # the identifier empty so the next sync fills it from the bank.
        next unless iban && iban_checksum_valid?(iban)

        record.update_columns(account_identifier: iban, account_identifier_scheme: "IBAN")
      end
    end

    def iban_checksum_valid?(value)
      return false unless value.match?(/\A[A-Z]{2}\d{2}[A-Z0-9]{11,30}\z/)

      (value[4..] + value[0, 4]).gsub(/[A-Z]/) { |letter| (letter.ord - 55).to_s }.to_i % 97 == 1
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
    def read_legacy_iban(record)
      record.iban
    rescue ActiveRecord::Encryption::Errors::Decryption
      nil
    end
end
