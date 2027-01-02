# Everything that is signed in to a user's account, as shown in the security
# settings: web sessions, mobile app devices and support sessions of
# administrators signed in as the user.
class SignInList
  attr_reader :sessions, :mobile_devices, :support_sessions

  # `current_session` is the session of the request, which during a support
  # session belongs to the administrator, not to `user`. `actor` is the
  # person behind the request (Current.true_user).
  def initialize(user:, current_session:, actor:)
    @current_session = current_session
    @can_sign_out = actor == user
    @sessions = user.signed_in_sessions.to_a
    @mobile_devices = user.signed_in_mobile_devices.to_a
    @mobile_app_without_device = user.mobile_app_signed_in_without_device?
    @support_sessions = user.support_sessions_signed_in_as_self.to_a
  end

  def current?(session_record)
    current_session.present? && session_record.id == current_session.id
  end

  def can_sign_out?
    @can_sign_out
  end

  def mobile_app_without_device?
    @mobile_app_without_device
  end

  def others_signed_in?
    sessions.any? { |session_record| !current?(session_record) } ||
      mobile_devices.any? ||
      mobile_app_without_device?
  end

  private

    attr_reader :current_session
end
