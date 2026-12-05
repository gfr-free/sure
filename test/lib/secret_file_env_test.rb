# frozen_string_literal: true

require "test_helper"
require "open3"

class SecretFileEnvTest < ActiveSupport::TestCase
  setup do
    @dir = Dir.mktmpdir
  end

  teardown do
    FileUtils.remove_entry(@dir)
  end

  test "sets each listed variable from its _FILE path" do
    env = SecretFileEnv::VARIABLES.to_h { |name| [ "#{name}_FILE", secret_file(name.downcase, "#{name.downcase}-value\n") ] }

    SecretFileEnv.load!(env)

    SecretFileEnv::VARIABLES.each do |name|
      assert_equal "#{name.downcase}-value", env[name]
    end
  end

  test "removes trailing line breaks but keeps other whitespace" do
    env = { "SECRET_KEY_BASE_FILE" => secret_file("skb", " value with spaces \r\n\n") }

    SecretFileEnv.load!(env)

    assert_equal " value with spaces ", env["SECRET_KEY_BASE"]
  end

  test "leaves variables alone without a _FILE path" do
    env = { "SECRET_KEY_BASE" => "from-env", "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => "  " }

    SecretFileEnv.load!(env)

    assert_equal "from-env", env["SECRET_KEY_BASE"]
    assert_nil env["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"]
  end

  # compose.example.yml passes unset keys as empty strings.
  test "treats an empty variable as unset" do
    env = {
      "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY" => "",
      "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => secret_file("primary", "primary-value")
    }

    SecretFileEnv.load!(env)

    assert_equal "primary-value", env["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"]
  end

  test "does not read _FILE variables outside the list" do
    env = {
      "SSL_CA_FILE" => secret_file("ca", "certificate"),
      "RAILS_ENV_FILE" => secret_file("rails_env", "development"),
      "SMTP_USERNAME_FILE" => secret_file("smtp_user", "user")
    }

    SecretFileEnv.load!(env)

    assert_nil env["SSL_CA"]
    assert_nil env["RAILS_ENV"]
    assert_nil env["SMTP_USERNAME"]
  end

  # Strings in the code that look like the name of a secret, but are not one
  # or have a better way than a file.
  NOT_FILE_SECRETS = {
    "ANTHROPIC_MAX_TOKENS" => "a number",
    "LLM_MAX_HISTORY_TOKENS" => "a number",
    "LLM_MAX_RESPONSE_TOKENS" => "a number",
    "ONCHAIN_MAX_TOKENS_PER_ADDRESS" => "a number",
    "SOLANA_TOKEN_LIST_URL" => "a public URL",
    "INVALID_PUBLIC_TOKEN" => "a Plaid error code",
    "SECRET_KEY_BASE_DUMMY" => "a flag for asset builds",
    "EXTERNAL_ASSISTANT_SESSION_KEY" => "the name of an agent session",
    "LANGFUSE_PUBLIC_KEY" => "a public key",
    "WEB_PUSH_VAPID_PUBLIC_KEY" => "a public key",
    "GCS_KEYFILE" => "already the path of a file",
    "GCS_KEYFILE_JSON" => "multi-line JSON; GCS_KEYFILE takes the path of the file instead",
    SecretFileEnv::LOADED_MARKER => "lists names, holds no secret"
  }.freeze

  SECRET_NAME = /SECRET|PASSWORD|TOKEN|API_KEY|PRIVATE_KEY|MASTER_KEY|KEY_BASE|SALT|AUTHENTICATION|_DSN\z|CREDENTIAL|KEYFILE/

  # Rails reads these itself; the app code never names them.
  READ_BY_RAILS = %w[SECRET_KEY_BASE RAILS_MASTER_KEY DATABASE_URL].freeze

  test "every secret the code reads has a _FILE variant or a reason not to" do
    missing = names_in_code.grep(SECRET_NAME) - SecretFileEnv::VARIABLES - NOT_FILE_SECRETS.keys

    assert_empty missing, "Add these to SecretFileEnv::VARIABLES, or to NOT_FILE_SECRETS with a reason"
  end

  test "every listed variable is still read somewhere" do
    unused = SecretFileEnv::VARIABLES - names_in_code - READ_BY_RAILS

    assert_empty unused, "Remove these from SecretFileEnv::VARIABLES"
  end

  test "lists each variable once" do
    assert_equal SecretFileEnv::VARIABLES.uniq, SecretFileEnv::VARIABLES
  end

  test "refuses a variable that is set both directly and as a file" do
    env = { "SECRET_KEY_BASE" => "from-env", "SECRET_KEY_BASE_FILE" => secret_file("skb", "from-file") }

    error = assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }

    assert_includes error.message, "Both SECRET_KEY_BASE and SECRET_KEY_BASE_FILE are set"
    assert_equal "from-env", env["SECRET_KEY_BASE"]
  end

  # A Puma restart or a child process inherits both variables.
  test "accepts a variable that already holds the file's value" do
    env = { "SECRET_KEY_BASE" => "same", "SECRET_KEY_BASE_FILE" => secret_file("skb", "same\n") }

    SecretFileEnv.load!(env)

    assert_equal "same", env["SECRET_KEY_BASE"]
  end

  test "reads a changed file again in a process started from this one" do
    path = secret_file("smtp", "old-password\n")
    parent = { "SMTP_PASSWORD_FILE" => path }
    SecretFileEnv.load!(parent)

    File.write(path, "rotated-password\n")
    child = parent.dup
    SecretFileEnv.load!(child)

    assert_equal "rotated-password", child["SMTP_PASSWORD"]
  end

  test "still refuses a different value that did not come from a file" do
    env = {
      "SMTP_PASSWORD" => "set-directly",
      "SMTP_PASSWORD_FILE" => secret_file("smtp", "from-file"),
      SecretFileEnv::LOADED_MARKER => "OPENAI_ACCESS_TOKEN"
    }

    assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }
  end

  test "marks only the variables it took from files" do
    env = { "SMTP_PASSWORD_FILE" => secret_file("smtp", "pw"), SecretFileEnv::LOADED_MARKER => "OPENAI_ACCESS_TOKEN" }

    SecretFileEnv.load!(env)

    assert_equal "SMTP_PASSWORD", env[SecretFileEnv::LOADED_MARKER]


    without_files = env.except("SMTP_PASSWORD_FILE")
    SecretFileEnv.load!(without_files)

    assert_nil without_files[SecretFileEnv::LOADED_MARKER]
  end

  test "removes a byte order mark" do
    env = { "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => secret_file("primary", "\uFEFFprimary-value\n") }

    SecretFileEnv.load!(env)

    assert_equal "primary-value", env["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"]
  end

  test "refuses a file that is not text" do
    path = File.join(@dir, "binary")
    File.binwrite(path, "\xFF\xFEkey".b)
    env = { "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => path }

    error = assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }

    assert_includes error.message, "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE must contain text"
  end

  test "refuses a file with a NUL byte" do
    env = { "SMTP_PASSWORD_FILE" => secret_file("smtp", "pass\0word\n") }

    error = assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }

    assert_includes error.message, "SMTP_PASSWORD_FILE must contain text"
  end

  test "refuses a missing file" do
    env = { "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => File.join(@dir, "missing") }

    error = assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }

    assert_includes error.message, "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE could not be read"
  end

  test "refuses a directory" do
    env = { "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => @dir }

    assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }
  end

  test "refuses a file that is not a regular file" do
    env = { "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => "/dev/null" }

    error = assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }

    assert_includes error.message, "is not a regular file"
  end

  test "follows a symlink, as Kubernetes mounts secrets" do
    target = secret_file("target", "primary-value\n")
    link = File.join(@dir, "link")
    File.symlink(target, link)
    env = { "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => link }

    SecretFileEnv.load!(env)

    assert_equal "primary-value", env["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"]
  end

  test "refuses a file larger than any key" do
    env = { "SECRET_KEY_BASE_FILE" => secret_file("big", "a" * (SecretFileEnv::MAX_BYTES + 1)) }

    error = assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }

    assert_includes error.message, "larger than"
  end

  # Typical copy mistakes when moving keys out of .env. Each would otherwise
  # become a different key and encrypt new data with it.
  test "refuses values copied with their .env syntax or several values in one file" do
    {
      "two lines" => "first-key\nsecond-key\n",
      "name and value" => "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY=primary-value\n",
      "exported name and value" => "export ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY=primary-value\n",
      "double quotes" => "\"primary-value\"\n",
      "single quotes" => "'primary-value'\n"
    }.each do |label, content|
      env = { "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => secret_file(label.tr(" ", "_"), content) }

      assert_raises(SecretFileEnv::Error, label) { SecretFileEnv.load!(env) }
      assert_nil env["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"], label
    end
  end

  test "keeps a quote inside the value" do
    env = { "SECRET_KEY_BASE_FILE" => secret_file("skb", "abc\"def\n") }

    SecretFileEnv.load!(env)

    assert_equal "abc\"def", env["SECRET_KEY_BASE"]
  end

  test "refuses an empty file" do
    env = { "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT_FILE" => secret_file("salt", "  \t\n") }

    error = assert_raises(SecretFileEnv::Error) { SecretFileEnv.load!(env) }

    assert_includes error.message, "points to an empty file"
  end

  # Boots the app like a container with Docker secrets, so the call in
  # config/application.rb is covered and the keys reach Active Record
  # Encryption through the existing ENV branch of its initializer.
  test "the app boots with its secrets and encryption keys read from files" do
    script = <<~RUBY
      puts ENV["SECRET_KEY_BASE"]
      puts ActiveRecord::Encryption.config.primary_key
      puts ActiveRecordEncryptionConfig.explicitly_configured?
    RUBY
    env = child_env.merge(
      "SECRET_KEY_BASE_FILE" => secret_file("skb", "skb-from-file\n"),
      "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => secret_file("primary", "primary-from-file\n"),
      "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY_FILE" => secret_file("deterministic", "deterministic-from-file\n"),
      "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT_FILE" => secret_file("salt", "salt-from-file\n")
    )

    output, status = Open3.capture2e(env, Rails.root.join("bin/rails").to_s, "runner", script, chdir: Rails.root.to_s)

    assert status.success?, output
    assert_equal [ "skb-from-file", "primary-from-file", "true" ], output.lines.last(3).map(&:strip)
  end

  # Two of the three keys from files is a partial configuration; the
  # existing check must still stop the boot instead of deriving keys.
  test "the app does not boot when only some encryption keys come from files" do
    env = child_env.merge(
      "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => secret_file("primary", "primary-from-file\n"),
      "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY_FILE" => secret_file("deterministic", "deterministic-from-file\n")
    )

    output, status = Open3.capture2e(env, Rails.root.join("bin/rails").to_s, "runner", "puts :booted", chdir: Rails.root.to_s)

    refute status.success?
    assert_includes output, "Missing: ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"
    refute_includes output, "booted"
  end

  # database.yml reads POSTGRES_PASSWORD, so this also shows that secrets
  # resolve before the configuration files are evaluated.
  test "the app reads other secrets from files before its configuration" do
    script = <<~RUBY
      puts ActiveRecord::Base.configurations.configs_for(env_name: Rails.env).first.configuration_hash[:password]
      puts ENV["OPENAI_ACCESS_TOKEN"]
    RUBY
    # DATABASE_URL (set on CI) would override database.yml's password.
    env = child_env("POSTGRES_PASSWORD", "OPENAI_ACCESS_TOKEN").merge(
      "DATABASE_URL" => nil,
      "POSTGRES_PASSWORD_FILE" => secret_file("postgres_password", "db-password-from-file\n"),
      "OPENAI_ACCESS_TOKEN_FILE" => secret_file("openai", "openai-from-file\n")
    )

    output, status = Open3.capture2e(env, Rails.root.join("bin/rails").to_s, "runner", script, chdir: Rails.root.to_s)

    assert status.success?, output
    assert_equal [ "db-password-from-file", "openai-from-file" ], output.lines.last(2).map(&:strip)
  end

  test "the app does not boot when a secret file is missing" do
    env = child_env.merge("ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => File.join(@dir, "missing"))

    output, status = Open3.capture2e(env, Rails.root.join("bin/rails").to_s, "runner", "puts :booted", chdir: Rails.root.to_s)

    refute status.success?
    assert_includes output, "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE could not be read"
    refute_includes output, "booted"
  end

  private

    # Empty rather than unset, so neither the parent's environment nor dotenv
    # (which leaves existing variables alone) puts a second value or file next
    # to the ones a test sets. The loader treats empty variables as unset.
    def child_env(*names)
      names = ENCRYPTION_SECRETS if names.empty?
      names.flat_map { |name| [ [ name, "" ], [ "#{name}_FILE", "" ] ] }.to_h
    end

    ENCRYPTION_SECRETS = %w[
      SECRET_KEY_BASE
      ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY
      ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY
      ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT
    ].freeze

    # Names in quotes in the app's code and configuration, as ENV["NAME"],
    # ENV.fetch("NAME"), env_key: "NAME" and similar read them.
    def names_in_code
      @names_in_code ||= Dir.glob(Rails.root.join("{app,config,lib}/**/*.{rb,rake,yml,erb}"))
        .reject { |path| path.include?("/config/locales/") }
        .flat_map { |path| File.read(path).scan(/["']([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+)["']/).flatten }
        .uniq
    end

    def secret_file(name, content)
      path = File.join(@dir, name)
      File.write(path, content)
      path
    end
end
