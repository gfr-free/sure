class Settings::SessionsController < ApplicationController
  include SignInListGuard

  def destroy
    session_record = Current.user.signed_in_sessions.find(params[:id])

    if session_record.id == Current.session.id
      redirect_to settings_security_path, alert: t(".current_session")
      return
    end

    session_record.destroy!
    log_sign_out("session_signed_out", session_id: session_record.id)

    redirect_to settings_security_path, notice: t(".success")
  end

  def destroy_others
    counts = Current.user.sign_out_other_sessions!(current_session: Current.session)
    log_sign_out("other_sessions_signed_out", **counts)

    redirect_to settings_security_path, notice: t(".success")
  end
end
