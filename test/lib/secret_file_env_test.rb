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
    env = { "SSL_CA_FILE" => secret_file("ca", "certificate"), "SMTP_PASSWORD_FILE" => secret_file("smtp", "password") }

    SecretFileEnv.load!(env)

    assert_nil env["SSL_CA"]
    assert_nil env["SMTP_PASSWORD"]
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
    def child_env
      SecretFileEnv::VARIABLES.flat_map { |name| [ [ name, "" ], [ "#{name}_FILE", "" ] ] }.to_h
    end

    def secret_file(name, content)
      path = File.join(@dir, name)
      File.write(path, content)
      path
    end
end
