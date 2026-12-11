# frozen_string_literal: true

# Commands for the encryption key check (lib/encryption_key_check.rb). Both
# are exempt from the check at boot, so they run while the keys do not match.
namespace :security do
  desc "Turn on the encryption key check after verifying every encrypted value decrypts with the current keys"
  task :enable_encryption_check, [ :batch_size ] => :environment do |_, args|
    batch_size = args[:batch_size].to_i
    batch_size = 100 if batch_size <= 0

    fail_with = lambda do |error, message, extra = {}|
      puts({ ok: false, error: error, message: message }.merge(extra).to_json)
      exit 1
    end

    fail_with.call("encryption_not_configured", "Active Record encryption keys are not configured.") unless EncryptionKeyCheck.keys_configured?
    if EncryptionKeyCheck.previous_keys_configured?
      fail_with.call("key_rotation_in_progress", "Previous encryption keys are set. Finish the rotation with bin/rails \"security:backfill_encryption[100,0]\"; a clean run turns the check on.")
    end

    state = EncryptionKeyCheck.status
    case state
    when :current
      puts({ ok: true, status: "already_enabled" }.to_json)
      next
    when :disabled
      nil
    else
      fail_with.call("check_#{state}", "The check was not changed: #{EncryptionKeyCheck.failure_reason(state)} See #{EncryptionKeyCheck::DOCS}.")
    end

    failed_count, samples = EncryptionKeyCheck.undecryptable_values(batch_size: batch_size)
    unless failed_count.zero?
      fail_with.call("undecryptable_values", "#{failed_count} encrypted values do not decrypt with the current keys, so they are not the keys this data was encrypted with. The check was not turned on.", failed_count: failed_count, failed_samples: samples)
    end

    EncryptionKeyCheck.write!
    puts({ ok: true, status: "enabled" }.to_json)
  end

  desc "Replace the encryption key check with one for the current keys, without checking existing data"
  task reset_encryption_check: :environment do
    unless EncryptionKeyCheck.keys_configured?
      puts({ ok: false, error: "encryption_not_configured", message: "Active Record encryption keys are not configured." }.to_json)
      exit 1
    end

    previous = EncryptionKeyCheck.status
    EncryptionKeyCheck.write!
    puts({
      ok: true,
      previous_status: previous,
      status: "reset",
      warning: "Sure now accepts the current keys. Data encrypted with other keys stays unreadable."
    }.to_json)
  end
end
