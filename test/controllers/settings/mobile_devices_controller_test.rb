require "test_helper"

class Settings::MobileDevicesControllerTest < ActionDispatch::IntegrationTest
  setup do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
    @user = users(:family_member)
    @device = @user.mobile_devices.create!(device_id: "phone-1", device_name: "Phone", device_type: "android")
    @device.issue_token!
    sign_in @user
  end

  teardown do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
  end

  test "signs out the app on a device and writes an audit entry" do
    assert_difference -> { SecurityAuditLog.where(event_type: "mobile_device_signed_out").count }, 1 do
      delete settings_mobile_device_path(@device)
    end

    assert_redirected_to settings_security_path
    assert_equal I18n.t("settings.mobile_devices.destroy.success"), flash[:notice]
    assert_empty @device.active_tokens
    assert_equal({ "mobile_device_id" => @device.id }, SecurityAuditLog.last.metadata)
  end

  test "cannot sign out a device of another user" do
    foreign_device = users(:family_admin).mobile_devices.create!(device_id: "phone-2", device_name: "Phone", device_type: "ios")
    foreign_device.issue_token!

    delete settings_mobile_device_path(foreign_device)

    assert_response :not_found
    assert_not_empty foreign_device.active_tokens
  end

  test "an administrator signed in as the user cannot sign out the user's devices" do
    sign_in users(:sure_support_staff)
    post join_impersonation_sessions_path, params: { impersonation_session_id: impersonation_sessions(:in_progress).id }

    delete settings_mobile_device_path(@device)

    assert_redirected_to settings_security_path
    assert_not_empty @device.active_tokens
  end

  test "also signs out tokens the app refreshed through /oauth/token" do
    tokens = @device.issue_token!
    post "/oauth/token", params: {
      grant_type: "refresh_token",
      refresh_token: tokens[:refresh_token],
      client_id: MobileDevice.shared_oauth_application.uid
    }
    assert_response :success
    refreshed = Doorkeeper::AccessToken.by_token(JSON.parse(response.body).fetch("access_token"))
    assert_nil refreshed.mobile_device_id

    delete settings_mobile_device_path(@device)

    assert refreshed.reload.revoked?
  end

  test "a failing audit write does not undo the sign-out" do
    SecurityAuditLog.stubs(:log_sign_out!).raises(ActiveRecord::ActiveRecordError, "audit down")

    delete settings_mobile_device_path(@device)

    assert_redirected_to settings_security_path
    assert_empty @device.active_tokens
  end
end
