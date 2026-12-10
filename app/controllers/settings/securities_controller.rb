class Settings::SecuritiesController < ApplicationController
  include DemoMfaRestriction

  layout "settings"

  def show
    @breadcrumbs = [
      [ t("breadcrumbs.home"), root_path ],
      [ t("breadcrumbs.security"), nil ]
    ]
    @oidc_identities = Current.user.oidc_identities.order(:provider)
    @webauthn_credentials = Current.user.webauthn_credentials.order(created_at: :asc)
    self_hosted = Rails.application.config.app_mode.self_hosted?
    @encryption_unconfigured = self_hosted && !ActiveRecordEncryptionConfig.ready?
    @encryption_using_compromised_secret = self_hosted && !@encryption_unconfigured &&
      !ActiveRecordEncryptionConfig.explicitly_configured? &&
      ActiveRecordEncryptionConfig.using_known_compromised_secret_key_base?
    @encryption_key_check_off = self_hosted && !@encryption_unconfigured && encryption_key_check_off?
  end

  private
    # Only someone who runs the server can turn the check on. During a key
    # rotation the enable command refuses; the backfill writes the check instead.
    def encryption_key_check_off?
      return false unless Current.user.manages_instance_settings?
      return false if EncryptionKeyCheck.previous_keys_configured?

      !EncryptionKeyCheck.enabled?
    rescue ActiveRecord::StatementInvalid
      false
    end
end
