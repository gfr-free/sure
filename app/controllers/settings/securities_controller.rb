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
    @sign_ins = SignInList.new(user: Current.user, current_session: Current.session, actor: Current.true_user) unless demo_family_mfa_restricted?
    self_hosted = Rails.application.config.app_mode.self_hosted?
    @encryption_unconfigured = self_hosted && !ActiveRecordEncryptionConfig.ready?
    @encryption_using_compromised_secret = self_hosted && !@encryption_unconfigured &&
      !ActiveRecordEncryptionConfig.explicitly_configured? &&
      ActiveRecordEncryptionConfig.using_known_compromised_secret_key_base?
  end
end
