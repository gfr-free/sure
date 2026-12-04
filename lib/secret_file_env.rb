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

  class Error < StandardError; end

  module_function

  def load!(env = ENV)
    VARIABLES.each do |name|
      path = env["#{name}_FILE"]
      next if blank?(path)

      unless blank?(env[name])
        raise Error, "Both #{name} and #{name}_FILE are set. Set only one of them."
      end

      env[name] = read(name, path)
    end
  end

  # Trailing line breaks are removed, as editors and `echo` add them; any
  # other whitespace stays, because it is part of the value.
  def read(name, path)
    value = File.read(path).sub(/[\r\n]+\z/, "")
    raise Error, "#{name}_FILE points to an empty file: #{path}" if value.empty?

    value
  rescue SystemCallError, IOError => e
    raise Error, "#{name}_FILE could not be read (#{e.message})"
  end

  def blank?(value)
    value.nil? || value.strip.empty?
  end
end
