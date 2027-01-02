# Production only. An earlier version of CarryIbanOverToAccountIdentification
# copied legacy accounts.iban / merchants.iban values without checking them,
# and some of those didn't decrypt to an IBAN. An identifier stored under the
# IBAN scheme that fails the IBAN check makes every save of the record fail
# validation, which stops the account's provider sync. Clear those so the
# next sync fills them from the bank again. Valid identifiers stay untouched.
class ClearInvalidCarriedOverIbans < ActiveRecord::Migration[8.1]
  class LegacyAccount < ActiveRecord::Base
    self.table_name = "accounts"

    if ActiveRecordEncryptionConfig.ready?
      encrypts :account_identifier
    end
  end

  class LegacyMerchant < ActiveRecord::Base
    self.table_name = "merchants"
    self.inheritance_column = nil

    if ActiveRecordEncryptionConfig.ready?
      encrypts :account_identifier
    end
  end

  def up
    clear_invalid_ibans(LegacyAccount) if column_exists?(:accounts, :account_identifier)
    clear_invalid_ibans(LegacyMerchant) if column_exists?(:merchants, :account_identifier)
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private
    def clear_invalid_ibans(model)
      model.reset_column_information
      return unless model.column_names.include?("account_identifier_scheme")

      clearable = %w[account_identifier account_identifier_scheme account_identifier_issuer]
        .select { |column| model.column_names.include?(column) }

      model.where(account_identifier_scheme: "IBAN").where.not(account_identifier: nil).find_each do |record|
        next if iban_checksum_valid?(read_identifier(record))

        record.update_columns(clearable.index_with(nil))
      end
    end

    # A value that no longer decrypts is invalid as well.
    def read_identifier(record)
      record.account_identifier.to_s
    rescue ActiveRecord::Encryption::Errors::Decryption
      ""
    end

    def iban_checksum_valid?(value)
      return false unless value.match?(/\A[A-Z]{2}\d{2}[A-Z0-9]{11,30}\z/)

      (value[4..] + value[0, 4]).gsub(/[A-Z]/) { |letter| (letter.ord - 55).to_s }.to_i % 97 == 1
    end
end
