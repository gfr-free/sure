# frozen_string_literal: true

require "test_helper"
require "rake"
require "minitest/mock"

class EncryptionKeyCheckTest < ActiveSupport::TestCase
  KEYS = %i[primary_key deterministic_key key_derivation_salt].freeze

  setup do
    skip "Encryption not configured" unless EncryptionKeyCheck.keys_configured?
    @config = ActiveRecord::Encryption.config
    @original_keys = KEYS.index_with { |key| @config.public_send(key) }
    @original_previous = @config.previous_schemes.dup
    @logger = Logger.new(@log = StringIO.new)
  end

  teardown do
    next unless @config

    @original_keys.each { |key, value| @config.public_send("#{key}=", value) }
    @config.previous_schemes = @original_previous
  end

  test "is disabled until a check value is stored" do
    assert_equal :disabled, EncryptionKeyCheck.status
  end

  test "is enabled once any check value is stored, even a damaged one" do
    assert_not EncryptionKeyCheck.enabled?

    EncryptionKeyCheck.write!
    assert EncryptionKeyCheck.enabled?

    Setting.connection.execute("UPDATE settings SET value = 'damaged' WHERE var = 'encryption_key_check'")
    assert EncryptionKeyCheck.enabled?
  end

  test "accepts the keys the check value was written with" do
    EncryptionKeyCheck.write!

    assert_equal :current, EncryptionKeyCheck.status
  end

  KEYS.each do |key|
    test "rejects a changed #{key}" do
      EncryptionKeyCheck.write!
      @config.public_send("#{key}=", "changed-#{key}")

      # Rails' shared key generator keeps the salt it first read; a new
      # process reads the changed one, as a fresh generator does here.
      ActiveRecord::Encryption.with_encryption_context(key_generator: ActiveRecord::Encryption::KeyGenerator.new) do
        assert_equal :mismatch, EncryptionKeyCheck.status
      end
    end
  end

  test "rejects a stored check when no keys are configured" do
    EncryptionKeyCheck.write!
    @config.primary_key = nil

    assert_equal :unconfigured, EncryptionKeyCheck.status
  end

  test "accepts old keys only as a previous scheme" do
    EncryptionKeyCheck.write!
    old = @original_keys
    use_new_keys!

    assert_equal :mismatch, EncryptionKeyCheck.status

    @config.previous = ActiveRecordEncryptionConfig.previous_schemes(
      ActiveRecordEncryptionConfig::PREVIOUS_ENV_KEYS.to_h { |key, env| [ env, old[key] ] }
    )
    assert_equal :previous, EncryptionKeyCheck.status

    EncryptionKeyCheck.write!
    assert_equal :current, EncryptionKeyCheck.status, "a rewrite moves the check to the current keys"
  end

  test "a previous scheme does not make a check under unknown keys pass" do
    EncryptionKeyCheck.write!
    use_new_keys!
    @config.previous = ActiveRecordEncryptionConfig.previous_schemes(
      ActiveRecordEncryptionConfig::PREVIOUS_ENV_KEYS.to_h { |_key, env| [ env, "unrelated-#{env}" ] }
    )

    assert_equal :mismatch, EncryptionKeyCheck.status
  end

  [ "not yaml: [", "--- just a string\n", "--- !ruby/object:OpenStruct\ntable: {}\n",
    { "version" => 99, "random" => "x", "deterministic" => "y" }.to_yaml,
    { "version" => 1, "random" => "x" }.to_yaml ].each_with_index do |raw, index|
    test "treats a damaged check row as malformed (#{index})" do
      store_raw(raw)

      assert_equal :malformed, EncryptionKeyCheck.status
    end
  end

  test "a check value under another key fails even if its structure is valid" do
    store_raw({ "version" => 1, "random" => "{\"p\":\"x\",\"h\":{\"iv\":\"a\",\"at\":\"b\"}}", "deterministic" => "nope" }.to_yaml)

    assert_equal :mismatch, EncryptionKeyCheck.status
  end

  test "boot passes with matching keys and stops with a clear message otherwise" do
    EncryptionKeyCheck.write!
    assert_nil EncryptionKeyCheck.boot!(service: true, logger: @logger)

    use_new_keys!
    error = assert_raises(EncryptionKeyCheck::Error) { EncryptionKeyCheck.boot!(service: false, logger: @logger) }
    assert_match "do not match", error.message
    assert_match "security:reset_encryption_check", error.message
  end

  test "boot stops on a malformed or unconfigured check" do
    store_raw("garbage")
    assert_raises(EncryptionKeyCheck::Error) { EncryptionKeyCheck.boot!(service: true, logger: @logger) }

    EncryptionKeyCheck.write!
    @config.primary_key = nil
    error = assert_raises(EncryptionKeyCheck::Error) { EncryptionKeyCheck.boot!(service: true, logger: @logger) }
    assert_match "no Active Record encryption keys", error.message
  end

  test "boot warns during a key rotation" do
    EncryptionKeyCheck.write!
    old = @original_keys
    use_new_keys!
    @config.previous = ActiveRecordEncryptionConfig.previous_schemes(
      ActiveRecordEncryptionConfig::PREVIOUS_ENV_KEYS.to_h { |key, env| [ env, old[key] ] }
    )

    EncryptionKeyCheck.boot!(service: true, logger: @logger)

    assert_match "previous key", @log.string
  end

  test "boot leaves an existing installation without a check alone" do
    EncryptionKeyCheck.boot!(service: true, logger: @logger)

    assert_equal :disabled, EncryptionKeyCheck.status
    assert_match "security:enable_encryption_check", @log.string
  end

  test "boot turns the check on for a new installation" do
    EncryptionKeyCheck.stubs(:new_installation?).returns(true)

    EncryptionKeyCheck.boot!(service: true, logger: @logger)

    assert_equal :current, EncryptionKeyCheck.status
  end

  test "boot keeps the first check written by a concurrent process" do
    EncryptionKeyCheck.stubs(:new_installation?).returns(true)
    first = nil
    # The other process stores its value after this one found none.
    concurrent_write = lambda do |**|
      EncryptionKeyCheck.write!
      first = stored_raw
      [ 0, [] ]
    end

    EncryptionKeyCheck.stub(:undecryptable_values, concurrent_write) do
      EncryptionKeyCheck.boot!(service: true, logger: @logger)
    end

    assert_not_nil first
    assert_equal first, stored_raw
    assert_equal :current, EncryptionKeyCheck.status
  end

  test "boot does not turn the check on while migrations are pending" do
    EncryptionKeyCheck.stubs(:new_installation?).returns(true)
    EncryptionKeyCheck.stubs(:migrations_pending?).returns(true)
    EncryptionKeyCheck.expects(:undecryptable_values).never

    EncryptionKeyCheck.boot!(service: true, logger: @logger)

    assert_equal :disabled, EncryptionKeyCheck.status
  end

  test "a database that refuses the write leaves the check off" do
    EncryptionKeyCheck.stubs(:new_installation?).returns(true)
    EncryptionKeyCheck.stubs(:upsert).raises(ActiveRecord::StatementInvalid, "read-only transaction")

    EncryptionKeyCheck.boot!(service: true, logger: @logger)

    assert_match "could not be turned on", @log.string
  end

  test "a failing read stops services and is skipped by other commands" do
    EncryptionKeyCheck.stubs(:status).raises(ActiveRecord::StatementInvalid, "permission denied")

    assert_raises(EncryptionKeyCheck::Error) { EncryptionKeyCheck.boot!(service: true, logger: @logger) }
    assert_nil EncryptionKeyCheck.boot!(service: false, logger: @logger)
  end

  test "boot does not turn the check on for a new installation with undecryptable data" do
    EncryptionKeyCheck.stubs(:new_installation?).returns(true)
    EncryptionKeyCheck.stubs(:undecryptable_values).returns([ 1, [] ])

    EncryptionKeyCheck.boot!(service: true, logger: @logger)

    assert_equal :disabled, EncryptionKeyCheck.status
  end

  test "boot does not turn the check on during a key rotation" do
    EncryptionKeyCheck.stubs(:new_installation?).returns(true)
    @config.previous = ActiveRecordEncryptionConfig.previous_schemes(
      ActiveRecordEncryptionConfig::PREVIOUS_ENV_KEYS.to_h { |_key, env| [ env, "old-#{env}" ] }
    )

    EncryptionKeyCheck.boot!(service: true, logger: @logger)

    assert_equal :disabled, EncryptionKeyCheck.status
  end

  test "new installation means no users" do
    assert_not EncryptionKeyCheck.new_installation?(ActiveRecord::Base.connection)

    empty = Struct.new(:tables) do
      def data_source_exists?(name) = tables.include?(name)
      def select_value(_sql) = nil
    end
    assert EncryptionKeyCheck.new_installation?(empty.new(%w[users]))
    assert_not EncryptionKeyCheck.new_installation?(empty.new([])), "no users table yet"
  end

  test "boot mode" do
    mode = ->(**options) { EncryptionKeyCheck.boot_mode(rake_tasks: [], server: false, sidekiq: false, **options) }

    assert_equal :skip, mode.call(test: true, server: true)
    assert_equal :service, mode.call(server: true)
    assert_equal :service, mode.call(sidekiq: true)
    assert_equal :command, mode.call
    assert_equal :command, mode.call(rake_tasks: %w[db:migrate])
    assert_equal :command, mode.call(rake_tasks: [ "security:backfill_encryption[100,0]" ])
    assert_equal :skip, mode.call(rake_tasks: %w[security:reset_encryption_check])
    assert_equal :skip, mode.call(rake_tasks: [ "security:enable_encryption_check[500]" ])
    assert_equal :skip, mode.call(rake_tasks: %w[assets:precompile db:encryption:init])
    assert_equal :command, mode.call(rake_tasks: %w[db:create db:migrate]), "one checked task is enough"
  end

  test "an unreachable database stops services and is skipped by other commands" do
    ActiveRecord::Base.stubs(:connection).raises(ActiveRecord::ConnectionNotEstablished, "down")

    assert_raises(EncryptionKeyCheck::Error) { EncryptionKeyCheck.boot!(service: true, logger: @logger) }
    assert_nil EncryptionKeyCheck.boot!(service: false, logger: @logger)
  end

  test "image builds skip the check" do
    ActiveRecord::Base.expects(:connection).never

    assert_nil EncryptionKeyCheck.boot!(service: true, env: { "SECRET_KEY_BASE_DUMMY" => "1" }, logger: @logger)
  end

  test "finds encrypted values that the current keys do not decrypt" do
    assert_equal [ 0, [] ], EncryptionKeyCheck.undecryptable_values, "fixtures are encrypted with the test keys"

    user = users(:family_admin)
    foreign = ActiveRecord::Encryption::DerivedSecretKeyProvider.new("foreign-primary")
    foreign_deterministic = ActiveRecord::Encryption::DeterministicKeyProvider.new("foreign-deterministic")
    encryptor = ActiveRecord::Encryption::Encryptor.new
    User.where(id: user.id).update_all([
      "first_name = ?, email = ?",
      encryptor.encrypt("Bob", key_provider: foreign),
      encryptor.encrypt("bob@example.com", key_provider: foreign_deterministic, cipher_options: { deterministic: true })
    ])

    count, samples = EncryptionKeyCheck.undecryptable_values

    assert_equal 2, count
    assert_equal %w[email first_name], samples.map { |sample| sample[:attribute] }.sort
    assert samples.all? { |sample| sample[:model] == "User" && sample[:id] == user.id }
  end

  test "ignores plaintext, also json that only resembles an envelope" do
    user = users(:family_admin)
    User.where(id: user.id).update_all(first_name: "Plain")
    KrakenItem.where(id: kraken_items(:one).id).update_all([ "raw_payload = ?::jsonb", { "p" => nil, "h" => "x" }.to_json ])

    assert_equal 0, EncryptionKeyCheck.undecryptable_values.first
  end

  test "finds a json envelope under another key" do
    foreign = ActiveRecord::Encryption::DerivedSecretKeyProvider.new("foreign-primary")
    envelope = ActiveRecord::Encryption::Encryptor.new.encrypt({ "lost" => true }.to_json, key_provider: foreign)
    KrakenItem.where(id: kraken_items(:one).id).update_all([ "raw_payload = ?::jsonb", envelope ])

    count, samples = EncryptionKeyCheck.undecryptable_values

    assert_equal 1, count
    assert_equal [ { model: "KrakenItem", attribute: "raw_payload", id: kraken_items(:one).id } ], samples
  end

  test "rotated values do not count as current" do
    old = @original_keys
    use_new_keys!
    @config.previous = ActiveRecordEncryptionConfig.previous_schemes(
      ActiveRecordEncryptionConfig::PREVIOUS_ENV_KEYS.to_h { |key, env| [ env, old[key] ] }
    )

    count, = EncryptionKeyCheck.undecryptable_values

    assert_operator count, :>, 0, "fixtures under the old keys must not pass as current"
  end

  private

    def use_new_keys!
      KEYS.each { |key| @config.public_send("#{key}=", "new-#{key}") }
    end

    def store_raw(raw)
      ActiveRecord::Base.connection.execute(ActiveRecord::Base.sanitize_sql([
        "INSERT INTO settings (var, value, created_at, updated_at) VALUES (?, ?, NOW(), NOW())",
        EncryptionKeyCheck::SETTING_VAR, raw
      ]))
    end

    def stored_raw
      ActiveRecord::Base.connection.select_value(ActiveRecord::Base.sanitize_sql([
        "SELECT value FROM settings WHERE var = ?", EncryptionKeyCheck::SETTING_VAR
      ]))
    end
end

class EncryptionKeyCheckTasksTest < ActiveSupport::TestCase
  setup do
    skip "Encryption not configured" unless EncryptionKeyCheck.keys_configured?
    Rails.application.load_tasks unless Rake::Task.task_defined?("security:enable_encryption_check")
    %w[security:enable_encryption_check security:reset_encryption_check].each { |name| Rake::Task[name].reenable }
    @config = ActiveRecord::Encryption.config
    @original_keys = %i[primary_key deterministic_key key_derivation_salt].index_with { |key| @config.public_send(key) }
    @original_previous = @config.previous_schemes.dup
  end

  teardown do
    next unless @config

    @original_keys.each { |key, value| @config.public_send("#{key}=", value) }
    @config.previous_schemes = @original_previous
  end

  test "enable turns the check on when every value decrypts" do
    result, status = run_task("security:enable_encryption_check")

    assert_nil status
    assert_equal "enabled", result["status"]
    assert_equal :current, EncryptionKeyCheck.status
  end

  test "enable reports an existing check" do
    EncryptionKeyCheck.write!

    result, = run_task("security:enable_encryption_check")

    assert_equal "already_enabled", result["status"]
  end

  test "enable refuses when values do not decrypt with the current keys" do
    foreign = ActiveRecord::Encryption::DerivedSecretKeyProvider.new("foreign-primary")
    User.where(id: users(:family_admin).id).update_all([ "first_name = ?", ActiveRecord::Encryption::Encryptor.new.encrypt("Bob", key_provider: foreign) ])

    result, status = run_task("security:enable_encryption_check")

    assert_equal 1, status
    assert_equal "undecryptable_values", result["error"]
    assert_equal 1, result["failed_count"]
    assert_equal :disabled, EncryptionKeyCheck.status
  end

  test "enable refuses during a key rotation" do
    @config.previous = ActiveRecordEncryptionConfig.previous_schemes(
      ActiveRecordEncryptionConfig::PREVIOUS_ENV_KEYS.to_h { |_key, env| [ env, "old-#{env}" ] }
    )

    result, status = run_task("security:enable_encryption_check")

    assert_equal 1, status
    assert_equal "key_rotation_in_progress", result["error"]
    assert_equal :disabled, EncryptionKeyCheck.status
  end

  test "enable does not replace a check that does not match" do
    EncryptionKeyCheck.write!
    @config.primary_key = "other"

    result, status = run_task("security:enable_encryption_check")

    assert_equal 1, status
    assert_equal "check_mismatch", result["error"]
    assert_equal :mismatch, EncryptionKeyCheck.status
  end

  test "reset accepts the current keys" do
    EncryptionKeyCheck.write!
    @config.primary_key = "other"

    result, status = run_task("security:reset_encryption_check")

    assert_nil status
    assert_equal "mismatch", result["previous_status"]
    assert_equal :current, EncryptionKeyCheck.status
  end

  test "reset refuses without keys" do
    @config.primary_key = nil

    result, status = run_task("security:reset_encryption_check")

    assert_equal 1, status
    assert_equal "encryption_not_configured", result["error"]
  end

  test "commands that repair the check are exempt from it at boot" do
    assert_includes EncryptionKeyCheck::UNCHECKED_TASKS, "security:enable_encryption_check"
    assert_includes EncryptionKeyCheck::UNCHECKED_TASKS, "security:reset_encryption_check"
    assert_includes EncryptionKeyCheck::UNCHECKED_TASKS, "db:encryption:init"
    assert_not_includes EncryptionKeyCheck::UNCHECKED_TASKS, "security:backfill_encryption"
    assert_not_includes EncryptionKeyCheck::UNCHECKED_TASKS, "db:migrate"
  end

  private

    def run_task(name)
      status = nil
      out, = capture_io do
        Rake::Task[name].invoke
      rescue SystemExit => e
        status = e.status
      end
      [ JSON.parse(out.lines.last), status ]
    end
end
