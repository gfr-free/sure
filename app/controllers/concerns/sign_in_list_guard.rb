# Sign-outs from the security settings' sign-in list are for the account
# owner only. A super admin signed in as the user through a support session
# sees the list but cannot end the user's sessions from it.
module SignInListGuard
  extend ActiveSupport::Concern

  included do
    before_action :reject_while_impersonating
  end

  private

    def reject_while_impersonating
      return if Current.true_user == Current.user

      redirect_to settings_security_path, alert: t("settings.sign_ins.impersonating")
    end
end
