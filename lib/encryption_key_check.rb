# frozen_string_literal: true

require "yaml"

# Stops Sure from running with Active Record encryption keys other than the
# ones its data was encrypted with.
#
# Rails never notices on its own: when the keys go missing from `.env`, a
# compose file that does not pass them is used, or SECRET_KEY_BASE changes
# while the keys are derived from it, Sure starts with different keys, writes
# new data with them, and older data stops decrypting (or, while the
# legacy-plaintext fallback is on, is silently read back as its ciphertext).
#
# A row in the settings table holds a known value encrypted with the keys in
# use, once non-deterministically (primary key) and once deterministically
# (deterministic key); both depend on the key derivation salt. At boot both
# have to decrypt, or the process stops.
#
# The check is switched on by an operator: `bin/rails
# security:enable_encryption_check` (after reading every encrypted value with
# the current keys) or a clean `bin/rails security:backfill_encryption`. A
# new, empty installation switches it on at its first start.
#
# Reads and writes the table with SQL rather than through Setting, like
# ActiveRecordEncryptionConfig.backfill_completed?, so it works before
# autoloading and does not depend on RailsSettings' cache.
module EncryptionKeyCheck
  SETTING_VAR = "encryption_key_check"
  FORMAT_VERSION = 1
  PLAINTEXT = "sure-encryption-key-check"

  # Commands that must run while the keys do not match: the ones that repair
  # the check, generate keys, or never read or write encrypted data.
  UNCHECKED_TASKS = %w[
    security:enable_encryption_check
    security:reset_encryption_check
    db:encryption:init
    db:create
    db:drop
    assets:precompile
    assets:clobber
  ].freeze

  DOCS = "docs/hosting/encryption.md#the-encryption-key-check"

  class Error < StandardError; end

  module_function

  # :disabled   no check value stored yet
  # :current    both values decrypt with the current keys
  # :previous   they decrypt only with a previous scheme (a key rotation)
  # :mismatch   they do not decrypt with any configured key
  # :unconfigured  a check value exists, but no encryption keys are configured
  # :malformed  the stored row is not a check value
  def status(connection = ActiveRecord::Base.connection)
    stored = read(connection)
    return :disabled if stored.equal?(:absent)
    return :malformed unless stored
    return :unconfigured unless keys_configured?

    random = decrypts_with(stored["random"], current_provider(:random), previous_providers(:random))
    deterministic = decrypts_with(stored["deterministic"], current_provider(:deterministic), previous_providers(:deterministic))
    return :mismatch unless random && deterministic
    return :current if random == :current && deterministic == :current

    :previous
  end

  # Called at boot (config/initializers/encryption_key_check.rb). `service`
  # is true for the web server and Sidekiq: they must be able to verify the
  # keys, so an unreachable database stops them. Other commands skip the
  # check when there is no database or no settings table yet.
  def boot!(service:, env: ENV, logger: Rails.logger)
    return if env["SECRET_KEY_BASE_DUMMY"].present?

    connection = connect(service)
    return unless connection && settings_table?(connection)

    state = begin
      status(connection)
    rescue ActiveRecord::StatementInvalid => e
      raise Error, "Sure stopped: the encryption key check could not be read (#{e.class}: #{e.message})." if service

      logger&.warn("[SECURITY] The encryption key check could not be read (#{e.class}); skipped for this command.")
      return
    end

    if state == :disabled
      state = enable_on_new_installation(connection, logger)
      return if state == :disabled
    end

    case state
    when :current
      nil
    when :previous
      logger&.warn("[SECURITY] The encryption key check only decrypts with a previous key. " \
        "Finish the key rotation with bin/rails \"security:backfill_encryption[100,0]\".")
    else
      raise Error, failure_message(state)
    end
  end

  # Every encrypted value that does not decrypt with the current keys alone.
  # Values that are not Rails ciphertext (legacy plaintext the backfill has
  # not encrypted yet) are skipped. Returns [count, samples].
  def undecryptable_values(batch_size: 100)
    count = 0
    samples = []

    each_encrypted_column do |model, column, deterministic|
      provider = current_provider(deterministic ? :deterministic : :random)
      key = model.primary_key
      scope = model.unscoped.where.not(model.arel_table[column].eq(nil))

      scope.in_batches(of: batch_size) do |batch|
        rows = model.connection.select_rows(batch.select(key, column).to_sql)
        rows.each do |id, raw|
          next unless ciphertext?(raw)
          next if decrypts?(raw, provider)

          count += 1
          samples << { model: model.name, attribute: column, id: id } if samples.size < 10
        end
      end
    end

    [ count, samples ]
  ensure
    # Leave no column lists cached from the scan behind for this process.
    ActiveRecord::Base.descendants.each(&:reset_column_information)
    ActiveRecord::Base.connection_pool.schema_cache.clear!
  end

  # Whether a check value is stored, valid or not. Used by the security
  # settings page to point admins to the enable command.
  def enabled?(connection = ActiveRecord::Base.connection)
    !read(connection).equal?(:absent)
  end

  # Stores the check value for the current keys, replacing any existing one.
  def write!(connection = ActiveRecord::Base.connection)
    upsert(connection, encoded_value, replace: true)
  end

  def keys_configured?
    config = ActiveRecord::Encryption.config
    config.primary_key.present? && config.deterministic_key.present? && config.key_derivation_salt.present?
  rescue ActiveRecord::Encryption::Errors::Configuration
    false
  end

  def previous_keys_configured?
    ActiveRecord::Encryption.config.previous_schemes.any?
  end

  def failure_reason(state)
    case state
    when :unconfigured
      "this database has an encryption key check, but no Active Record encryption keys are configured."
    when :malformed
      "the encryption key check in the settings table (var '#{SETTING_VAR}') is damaged."
    else
      "the Active Record encryption keys do not match the keys this database was encrypted with."
    end
  end

  def failure_message(state)
    <<~MSG
      Sure stopped: #{failure_reason(state)}
      Starting would write new data with the wrong keys and leave existing data unreadable.

      Common causes:
        - ACTIVE_RECORD_ENCRYPTION_* are missing, e.g. removed from .env
        - the compose file in use does not pass them to the app (another file, or the three lines missing)
        - SECRET_KEY_BASE changed while the encryption keys are derived from it
        - the database was restored from another installation

      Put the original keys back and start again.
      Only if you replaced the keys on purpose and accept that data encrypted with the old keys
      cannot be read any more, run: bin/rails security:reset_encryption_check
      Details: #{DOCS}
    MSG
  end

  # How the process that is booting is checked: :skip for test runs and for
  # commands that repair the check or never touch encrypted data, :service
  # for the web server and Sidekiq, :command for everything else.
  def boot_mode(rake_tasks:, server:, sidekiq:, test: false)
    return :skip if test

    # Rake keeps arguments in the task name: "task[500]".
    names = Array(rake_tasks).map { |task| task.sub(/\[.*\]\z/m, "") }
    return :skip if names.any? && (names - UNCHECKED_TASKS).empty?
    return :service if server || sidekiq

    :command
  end

  # -- internals ------------------------------------------------------------

  def connect(service)
    connection = ActiveRecord::Base.connection
    connection.verify!
    connection
  rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::NoDatabaseError => e
    raise Error, "Sure stopped: the database could not be reached to verify the encryption keys (#{e.class}: #{e.message})." if service

    nil
  end

  def settings_table?(connection)
    connection.data_source_exists?("settings")
  end

  # A new installation has no users yet, so the keys it starts with are the
  # ones all of its data will be encrypted with.
  def enable_on_new_installation(connection, logger)
    unless keys_configured? && !previous_keys_configured? && new_installation?(connection) &&
        !migrations_pending?(connection) && undecryptable_values.first.zero?
      logger&.info("[SECURITY] The encryption key check is off. Turn it on with " \
        "bin/rails security:enable_encryption_check so Sure refuses to start with the wrong keys; see #{DOCS}.") if keys_configured?
      return :disabled
    end

    # Web and worker can start at the same time: keep whichever value landed first.
    upsert(connection, encoded_value, replace: false)
    status(connection)
  rescue ActiveRecord::StatementInvalid => e
    # A read-only database or role cannot store it; the next start tries again.
    logger&.warn("[SECURITY] The encryption key check could not be turned on (#{e.class}).")
    :disabled
  end

  # The scan below reads every encrypted model's columns; doing that before
  # the migrations of this boot (db:prepare) would cache an outdated schema.
  def migrations_pending?(connection)
    connection.pool.migration_context.needs_migration?
  end

  def new_installation?(connection)
    connection.data_source_exists?("users") &&
      connection.select_value("SELECT 1 FROM users LIMIT 1").nil?
  end

  def read(connection)
    raw = connection.select_value(
      "SELECT value FROM settings WHERE var = #{connection.quote(SETTING_VAR)} LIMIT 1"
    )
    return :absent if raw.nil?

    # Untrusted input: safe_load keeps crafted YAML from building objects.
    value = YAML.safe_load(raw)
    return nil unless value.is_a?(Hash) && value["version"] == FORMAT_VERSION
    return nil unless value["random"].is_a?(String) && value["deterministic"].is_a?(String)

    value
  rescue Psych::Exception
    nil
  end

  def encoded_value
    encryptor = ActiveRecord::Encryption::Encryptor.new
    {
      "version" => FORMAT_VERSION,
      "random" => encryptor.encrypt(PLAINTEXT, key_provider: current_provider(:random), cipher_options: { deterministic: false }),
      "deterministic" => encryptor.encrypt(PLAINTEXT, key_provider: current_provider(:deterministic), cipher_options: { deterministic: true })
    }.to_yaml
  end

  def upsert(connection, value, replace:)
    conflict = replace ? "DO UPDATE SET value = EXCLUDED.value, updated_at = EXCLUDED.updated_at" : "DO NOTHING"
    connection.execute(
      "INSERT INTO settings (var, value, created_at, updated_at) " \
      "VALUES (#{connection.quote(SETTING_VAR)}, #{connection.quote(value)}, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP) " \
      "ON CONFLICT (var) #{conflict}"
    )
  end

  # Built from the configured keys alone, so a previous scheme cannot make a
  # value under an old key look current.
  def current_provider(kind)
    config = ActiveRecord::Encryption.config
    if kind == :deterministic
      ActiveRecord::Encryption::DeterministicKeyProvider.new(config.deterministic_key)
    else
      ActiveRecord::Encryption::DerivedSecretKeyProvider.new(config.primary_key)
    end
  end

  def previous_providers(kind)
    ActiveRecord::Encryption.config.previous_schemes
      .select { |scheme| scheme.deterministic? == (kind == :deterministic) }
      .map(&:key_provider)
      .compact
  end

  def decrypts_with(ciphertext, current, previous)
    return :current if decrypts?(ciphertext, current)

    :previous if previous.any? { |provider| decrypts?(ciphertext, provider) }
  end

  def decrypts?(ciphertext, key_provider)
    ActiveRecord::Encryption::Encryptor.new.decrypt(ciphertext, key_provider: key_provider)
    true
  rescue ActiveRecord::Encryption::Errors::Base
    false
  end

  # Rails' envelope {"p": ..., "h": {"iv": ..., "at": ...}}, matched in full
  # so plaintext JSON with a "p" key is not taken for ciphertext.
  def ciphertext?(raw)
    return false unless raw.is_a?(String) && raw.start_with?("{")

    envelope = JSON.parse(raw)
    envelope.is_a?(Hash) && envelope.keys.sort == %w[h p] && envelope["p"].is_a?(String) &&
      envelope["h"].is_a?(Hash) && envelope["h"].key?("iv") && envelope["h"].key?("at")
  rescue JSON::ParserError
    false
  end

  # Every encrypted column once, read from the models' own `encrypts`
  # declarations rather than a list that could miss one.
  def each_encrypted_column
    Rails.application.eager_load!
    seen = {}

    ActiveRecord::Base.descendants.each do |model|
      next if model.abstract_class? || !model.table_exists?

      Array(model.encrypted_attributes).each do |attribute|
        column = attribute.to_s
        next unless model.columns_hash.key?(column)
        next if seen[[ model.table_name, column ]]

        seen[[ model.table_name, column ]] = true
        yield model, column, encrypted_type(model, attribute).deterministic?
      end
    end
  end

  # `normalizes` wraps the encrypted type, so unwrap to reach it.
  def encrypted_type(model, attribute)
    type = model.type_for_attribute(attribute)
    type = type.cast_type while !type.is_a?(ActiveRecord::Encryption::EncryptedAttributeType) && type.respond_to?(:cast_type)
    type
  end
end
