require "test_helper"
require "open3"

class ImportEncryptionTest < ActiveSupport::TestCase
  setup do
    skip "Encryption not configured" unless User.encryption_ready?
    @family = families(:dylan_family)
  end

  test "stores the uploaded file encrypted and reads it back unchanged" do
    csv = "date,amount,name\n2024-01-15,-12.50,Bäckerei Müller €\n2024-01-16,100.00,Salary\n"

    import = @family.imports.create!(type: "TransactionImport", raw_file_str: csv)

    stored = stored_value(import)
    refute_includes stored, "Bäckerei"
    refute_includes stored, "2024-01-15"
    assert_equal csv, import.reload.raw_file_str
    assert_equal Encoding::UTF_8, import.raw_file_str.encoding
  end

  test "encrypts the same file differently each time" do
    csv = "date,amount,name\n2024-01-15,-12.50,Coffee\n"

    first = @family.imports.create!(type: "TransactionImport", raw_file_str: csv)
    second = @family.imports.create!(type: "TransactionImport", raw_file_str: csv)

    refute_equal stored_value(first), stored_value(second)
  end

  test "a large CSV is stored compressed, not larger than the plaintext" do
    csv = +"date,amount,name,category,notes\n"
    20_000.times { |i| csv << "2024-01-#{format('%02d', (i % 28) + 1)},-#{i}.#{i % 100},Merchant #{i % 500},Groceries,Note #{i}\n" }

    import = @family.imports.create!(type: "TransactionImport", raw_file_str: csv)

    assert_operator stored_value(import).bytesize, :<, csv.bytesize
    assert_equal csv, import.reload.raw_file_str
  end

  test "a Windows-1252 upload is converted to UTF-8 before it is encrypted" do
    csv = "date,amount,name\n2024-01-15,-12.50,Caf\xE9\n".b

    import = @family.imports.create!(type: "TransactionImport", raw_file_str: csv)

    assert_equal "date,amount,name\n2024-01-15,-12.50,Café\n", import.reload.raw_file_str
  end

  test "reads a file stored before encryption until the backfill has run" do
    import = @family.imports.create!(type: "TransactionImport")
    Import.where(id: import.id).update_all(raw_file_str: "date,amount,name\n2024-01-15,-1.00,Legacy\n")

    assert_equal "date,amount,name\n2024-01-15,-1.00,Legacy\n", Import.find(import.id).raw_file_str
  end

  test "an import without a file keeps raw_file_str nil" do
    import = @family.imports.create!(type: "TransactionImport")

    assert_nil stored_value(import)
    assert_not import.reload.uploaded?
  end

  test "a file with a NUL byte is imported without it and stays encrypted" do
    import = @family.imports.create!(type: "TransactionImport", raw_file_str: "date,amount,name\n2024-01-15,-1.00,A\u0000B\n")

    assert_equal "date,amount,name\n2024-01-15,-1.00,AB\n", import.reload.raw_file_str
    refute_includes stored_value(import), "2024-01-15"
  end

  test "an old SECRET_KEY_BASE given as previous key decrypts files encrypted with it" do
    old_base = SecureRandom.hex(64)
    keys = ActiveRecordEncryptionConfig.derived_keys(old_base)
    config = ActiveRecord::Encryption.config
    original_salt = config.key_derivation_salt
    config.key_derivation_salt = keys[:key_derivation_salt]
    old_provider = ActiveRecord::Encryption::DerivedSecretKeyProvider.new(
      keys[:primary_key], key_generator: ActiveRecord::Encryption::KeyGenerator.new)
    config.key_derivation_salt = original_salt
    ciphertext = ActiveRecord::Encryption.encryptor.encrypt("date,amount\n2024-01-01,1\n", key_provider: old_provider)

    output, status = Open3.capture2e(
      { ActiveRecordEncryptionConfig::PREVIOUS_SECRET_KEY_BASE_ENV => old_base, "PROBE" => ciphertext },
      Rails.root.join("bin/rails").to_s, "runner", 'print Import.type_for_attribute(:raw_file_str).deserialize(ENV.fetch("PROBE")).inspect',
      chdir: Rails.root.to_s
    )

    assert status.success?, output
    assert_equal "date,amount\n2024-01-01,1\n".inspect, output.lines.last.strip
  ensure
    config.key_derivation_salt = original_salt if config
  end

  private

    def stored_value(import)
      Import.connection.select_value(Import.where(id: import.id).select(:raw_file_str).to_sql)
    end
end
