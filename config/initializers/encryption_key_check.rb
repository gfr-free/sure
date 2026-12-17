# frozen_string_literal: true

require Rails.root.join("lib/encryption_key_check").to_s

# Refuses to boot with encryption keys other than the ones the data was
# encrypted with; see lib/encryption_key_check.rb. Runs after the keys are
# applied (config/initializers/active_record_encryption.rb). Tests check it
# directly instead, so their database is not touched at boot.
Rails.application.config.after_initialize do
  mode = EncryptionKeyCheck.boot_mode(
    rake_tasks: defined?(Rake.application) ? Rake.application.top_level_tasks : [],
    server: defined?(Rails::Server),
    sidekiq: defined?(Sidekiq) && Sidekiq.server?,
    test: Rails.env.test?
  )
  EncryptionKeyCheck.boot!(service: mode == :service) unless mode == :skip
end
