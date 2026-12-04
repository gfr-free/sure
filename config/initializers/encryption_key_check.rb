# frozen_string_literal: true

require Rails.root.join("lib/encryption_key_check").to_s

# Refuses to boot with encryption keys other than the ones the data was
# encrypted with; see lib/encryption_key_check.rb. Runs after the keys are
# applied (config/initializers/active_record_encryption.rb). Tests check it
# directly instead, so their database is not touched at boot.
Rails.application.config.after_initialize do
  next if Rails.env.test?

  rake_tasks = defined?(Rake.application) ? Rake.application.top_level_tasks : []
  next if rake_tasks.any? && (rake_tasks - EncryptionKeyCheck::UNCHECKED_TASKS).empty?

  service = defined?(Rails::Server) || (defined?(Sidekiq) && Sidekiq.server?)
  EncryptionKeyCheck.boot!(service: !!service)
end
