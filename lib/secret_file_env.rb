# frozen_string_literal: true

# Reads the secrets that sign sessions and decrypt stored data from files, so
# they can come from Docker or Kubernetes secrets instead of `.env`:
# `FOO_FILE=/run/secrets/foo` sets `FOO` to the content of that file.
#
# Limited to an allowlist so other variables ending in `_FILE` (SSL_CA_FILE,
# SSL_CERT_FILE, ...) keep their meaning. Any problem stops the boot: falling
# back to keys derived from SECRET_KEY_BASE would write new data with keys
# other than the ones the existing data was encrypted with.
module SecretFileEnv
  VARIABLES = %w[
    SECRET_KEY_BASE
    ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY
    ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY
    ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT
  ].freeze

  UTF8_BOM = "\xEF\xBB\xBF".b.freeze

  class Error < StandardError; end

  module_function

  def load!(env = ENV)
    VARIABLES.each do |name|
      path = env["#{name}_FILE"]
      next if blank?(path)

      value = read(name, path)
      current = env[name]

      # A process started from this one (a Puma restart, `system("bin/rails
      # ...")`) inherits both variables; the same value is not a conflict.
      if !blank?(current) && current != value
        raise Error, "Both #{name} and #{name}_FILE are set. Set only one of them."
      end

      env[name] = value
    end
  end

  # A byte order mark at the start and line breaks at the end are removed, as
  # editors and `echo` add them; any other whitespace is part of the value.
  def read(name, path)
    bytes = File.binread(path)
    bytes = bytes.delete_prefix(UTF8_BOM)
    value = bytes.force_encoding(Encoding::UTF_8)
    raise Error, "#{name}_FILE must contain text (UTF-8): #{path}" unless value.valid_encoding?

    value = value.sub(/[\r\n]+\z/, "")
    # Blank keys count as unset later on, which would mean derived keys.
    raise Error, "#{name}_FILE points to an empty file: #{path}" if value.strip.empty?

    value
  rescue SystemCallError, IOError => e
    raise Error, "#{name}_FILE could not be read (#{e.message})"
  end

  def blank?(value)
    value.nil? || value.strip.empty?
  end
end
