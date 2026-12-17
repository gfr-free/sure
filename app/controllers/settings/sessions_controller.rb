class Settings::SessionsController < ApplicationController
  include SignInListGuard

  def destroy
    session_record = Current.user.signed_in_sessions.find(params[:id])

    if session_record.id == Current.session.id
      redirect_to settings_security_path, alert: t(".current_session")
      return
    end

    ActiveRecord::Base.transaction do
      session_record.destroy!
      SecurityAuditLog.log_sign_out!(
        user: Current.user,
        event_type: "session_signed_out",
        request: request,
        actor: Current.true_user,
        session_id: session_record.id
      )
    end

    redirect_to settings_security_path, notice: t(".success")
  end

  def destroy_others
    ActiveRecord::Base.transaction do
      counts = Current.user.sign_out_other_sessions!(current_session: Current.session)
      SecurityAuditLog.log_sign_out!(
        user: Current.user,
        event_type: "other_sessions_signed_out",
        request: request,
        actor: Current.true_user,
        **counts
      )
    end

    redirect_to settings_security_path, notice: t(".success")
  end
end
