# frozen_string_literal: true

# Reads secrets from files, so they can come from Docker or Kubernetes secrets
# instead of `.env`: `FOO_FILE=/run/secrets/foo` sets `FOO` to the content of
# that file.
#
# Limited to an allowlist so other variables ending in `_FILE` (SSL_CA_FILE,
# SSL_CERT_FILE, COMPOSE_FILE, ...) keep their meaning, and no `*_FILE`
# variable can change settings that are not secrets. Any problem stops the
# boot: falling back to keys derived from SECRET_KEY_BASE would write new data
# with keys other than the ones the existing data was encrypted with, and a
# missing password would leave a feature (mail, sign-in, a provider) silently
# broken. test/lib/secret_file_env_test.rb fails when the code reads a new
# secret that is neither listed here nor exempted there.
module SecretFileEnv
  VARIABLES = %w[
    SECRET_KEY_BASE
    ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY
    ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY
    ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT

    OLD_SECRET_KEY_BASE
    ACTIVE_RECORD_ENCRYPTION_PREVIOUS_SECRET_KEY_BASE
    ACTIVE_RECORD_ENCRYPTION_PREVIOUS_PRIMARY_KEY
    ACTIVE_RECORD_ENCRYPTION_PREVIOUS_DETERMINISTIC_KEY
    ACTIVE_RECORD_ENCRYPTION_PREVIOUS_KEY_DERIVATION_SALT

    RAILS_MASTER_KEY
    POSTGRES_PASSWORD
    DATABASE_URL
    REDIS_URL
    REDIS_PASSWORD
    SIDEKIQ_WEB_PASSWORD

    SMTP_PASSWORD
    OIDC_CLIENT_SECRET
    GOOGLE_OAUTH_CLIENT_SECRET
    GITHUB_CLIENT_SECRET
    SNAPTRADE_OAUTH_CLIENT_SECRET

    OPENAI_ACCESS_TOKEN
    ANTHROPIC_ACCESS_TOKEN
    ANTHROPIC_API_KEY
    EMBEDDING_ACCESS_TOKEN
    EXTERNAL_ASSISTANT_TOKEN
    MCP_API_TOKEN
    LANGFUSE_SECRET_KEY
    QDRANT_API_KEY

    ALPHA_VANTAGE_API_KEY
    CHIMNIE_API_KEY
    EODHD_API_KEY
    JEV_API_KEY
    MANSA_API_KEY
    REALIE_API_KEY
    RENTCAST_API_KEY
    TERRASCOUTX_API_KEY
    TIINGO_API_KEY
    TINKOFF_INVEST_API_KEY
    TWELVE_DATA_API_KEY
    INDEXA_API_TOKEN
    TRADE_REPUBLIC_WAF_TOKEN
    PLAID_SECRET
    PLAID_EU_SECRET

    S3_SECRET_ACCESS_KEY
    GENERIC_S3_SECRET_ACCESS_KEY
    CLOUDFLARE_SECRET_ACCESS_KEY

    APNS_PRIVATE_KEY_BASE64
    WEB_PUSH_VAPID_PRIVATE_KEY
    SENTRY_DSN
    LOGTAIL_API_KEY
    SKYLIGHT_AUTHENTICATION
    STRIPE_SECRET_KEY
    STRIPE_WEBHOOK_SECRET
  ].freeze

  UTF8_BOM = "\xEF\xBB\xBF".b.freeze

  # Every listed secret is well under 4 KB; anything larger is the wrong file.
  MAX_BYTES = 4096

  class Error < StandardError; end

  module_function

  # Names whose value this loader took from a file. A process started from
  # this one (a Puma restart, `system("bin/rails ...")`) inherits both the
  # value and the *_FILE variable; for these names the value is the old
  # content of the file, not a second setting, so a file changed since (a
  # rotated password) is read again instead of refused.
  LOADED_MARKER = "SURE_SECRETS_FROM_FILES"

  def load!(env = ENV)
    from_files = env[LOADED_MARKER].to_s.split(",")
    loaded = []

    VARIABLES.each do |name|
      path = env["#{name}_FILE"]
      next if blank?(path)

      value = read(name, path)
      current = env[name]

      if !blank?(current) && current != value && !from_files.include?(name)
        raise Error, "Both #{name} and #{name}_FILE are set. Set only one of them."
      end

      env[name] = value
      loaded << name
    end

    if loaded.any?
      env[LOADED_MARKER] = loaded.join(",")
    else
      env.delete(LOADED_MARKER)
    end
  end

  # A byte order mark at the start and line breaks at the end are removed, as
  # editors and `echo` add them; any other whitespace is part of the value.
  # Shapes that are almost certainly a copy mistake (several lines, quotes
  # or `NAME=` taken over from .env) are refused rather than used as a key.
  def read(name, path)
    raise Error, "#{name}_FILE could not be read (no such file: #{path})" unless File.exist?(path)
    raise Error, "#{name}_FILE is not a regular file: #{path}" unless File.file?(path)

    bytes = File.open(path, "rb") { |file| file.read(MAX_BYTES + 1) } || "".b
    raise Error, "#{name}_FILE is larger than #{MAX_BYTES} bytes: #{path}" if bytes.bytesize > MAX_BYTES

    value = bytes.delete_prefix(UTF8_BOM).force_encoding(Encoding::UTF_8)
    # ENV cannot hold a NUL byte.
    raise Error, "#{name}_FILE must contain text (UTF-8): #{path}" unless value.valid_encoding? && !value.include?("\0")

    value = value.sub(/[\r\n]+\z/, "")
    # Blank keys count as unset later on, which would mean derived keys.
    raise Error, "#{name}_FILE points to an empty file: #{path}" if value.strip.empty?
    raise Error, "#{name}_FILE must hold the value on a single line: #{path}" if value.match?(/[\r\n]/)
    raise Error, "#{name}_FILE must hold only the value, without #{name}=: #{path}" if value.match?(/\A(?:export\s+)?#{name}=/)
    raise Error, "#{name}_FILE must hold the value without quotes: #{path}" if value.match?(/\A(["']).*\1\z/m)

    value
  rescue SystemCallError, IOError => e
    raise Error, "#{name}_FILE could not be read (#{e.message})"
  end

  def blank?(value)
    value.nil? || value.strip.empty?
  end
end
