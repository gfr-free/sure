require "test_helper"

class Settings::SessionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
    @user = users(:family_member)
    @user.sessions.destroy_all
    @other_session = @user.sessions.create!
    sign_in @user
    @current_session = Current.session
  end

  teardown do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
  end

  test "signs out another session of the user and writes an audit entry" do
    assert_difference -> { SecurityAuditLog.where(event_type: "session_signed_out").count }, 1 do
      delete settings_session_path(@other_session)
    end

    assert_redirected_to settings_security_path
    assert_equal I18n.t("settings.sessions.destroy.success"), flash[:notice]
    assert_not Session.exists?(@other_session.id)
    assert Session.exists?(@current_session.id)
    assert_equal @other_session.id, SecurityAuditLog.last.metadata["session_id"]
  end

  test "does not sign out the current session" do
    delete settings_session_path(@current_session)

    assert_redirected_to settings_security_path
    assert_equal I18n.t("settings.sessions.destroy.current_session"), flash[:alert]
    assert Session.exists?(@current_session.id)
  end

  test "cannot sign out a session of another user" do
    foreign_session = users(:family_admin).sessions.create!

    delete settings_session_path(foreign_session)

    assert_response :not_found
    assert Session.exists?(foreign_session.id)
  end

  test "signs out all other sessions and mobile apps" do
    device = @user.mobile_devices.create!(device_id: "phone-1", device_name: "Phone", device_type: "ios")
    device.issue_token!

    assert_difference -> { SecurityAuditLog.where(event_type: "other_sessions_signed_out").count }, 1 do
      delete destroy_others_settings_sessions_path
    end

    assert_redirected_to settings_security_path
    assert_equal I18n.t("settings.sessions.destroy_others.success"), flash[:notice]
    assert_equal [ @current_session.id ], @user.sessions.reload.pluck(:id)
    assert_empty device.active_tokens
    assert_equal({ "sessions" => 1, "app_tokens" => 1 }, SecurityAuditLog.last.metadata)

    get settings_security_path
    assert_response :success
  end

  test "an administrator signed in as the user cannot sign out the user's sessions" do
    admin = users(:sure_support_staff)
    sign_in admin
    post join_impersonation_sessions_path, params: { impersonation_session_id: impersonation_sessions(:in_progress).id }

    delete settings_session_path(@other_session)
    assert_redirected_to settings_security_path
    assert_equal I18n.t("settings.sign_ins.impersonating"), flash[:alert]

    delete destroy_others_settings_sessions_path
    assert_redirected_to settings_security_path

    assert Session.exists?(@other_session.id)
    assert Session.exists?(@current_session.id)
  end

  test "refuses sign-outs on the shared demo family" do
    Settings::SessionsController.any_instance.stubs(:demo_family_mfa_restricted?).returns(true)

    delete settings_session_path(@other_session)
    assert_redirected_to settings_security_path
    assert_equal I18n.t("settings.sign_ins.demo_restricted"), flash[:alert]

    delete destroy_others_settings_sessions_path
    assert Session.exists?(@other_session.id)
  end

  test "a failing audit write does not undo the sign-out" do
    SecurityAuditLog.stubs(:log_sign_out!).raises(ActiveRecord::ActiveRecordError, "audit down")

    delete settings_session_path(@other_session)

    assert_redirected_to settings_security_path
    assert_not Session.exists?(@other_session.id)
  end
end
