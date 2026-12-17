# Sign-outs from the security settings' sign-in list are for the account
# owner only. A super admin signed in as the user through a support session
# sees the list but cannot end the user's sessions from it. On the shared
# demo family the list is hidden and sign-outs are refused, because every
# visitor signs in as the same user.
module SignInListGuard
  extend ActiveSupport::Concern

  included do
    include DemoMfaRestriction

    before_action :reject_sign_outs_not_allowed
  end

  private

    def reject_sign_outs_not_allowed
      if demo_family_mfa_restricted?
        redirect_to settings_security_path, alert: t("settings.sign_ins.demo_restricted")
      elsif Current.true_user != Current.user
        redirect_to settings_security_path, alert: t("settings.sign_ins.impersonating")
      end
    end

    # Records a sign-out that already happened. A failing audit write must
    # not undo or block it: someone ending a session they don't trust needs
    # that to work even when the log is unavailable.
    def log_sign_out(event_type, **details)
      SecurityAuditLog.log_sign_out!(
        user: Current.user,
        event_type: event_type,
        request: request,
        actor: Current.true_user,
        **details
      )
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.error("[SignInList] Failed to write #{event_type} audit log: #{e.message}")
    end
end
