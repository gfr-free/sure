require "test_helper"

class MobileDeviceTest < ActiveSupport::TestCase
  setup do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
  end

  teardown do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
  end

  test "shared_oauth_application auto-creates application when missing" do
    Doorkeeper::Application.where(name: "Sure Mobile").destroy_all

    assert_difference("Doorkeeper::Application.count", 1) do
      app = MobileDevice.shared_oauth_application
      assert_equal "Sure Mobile", app.name
      assert_equal MobileDevice::CALLBACK_URL, app.redirect_uri
      assert_equal "read_write", app.scopes.to_s
      assert_not app.confidential
    end
  end

  test "shared_oauth_application ignores a same-named client with another redirect uri" do
    Doorkeeper::Application.where(name: "Sure Mobile").destroy_all
    # Registered before the real app, e.g. via dynamic client registration on
    # an instance where nobody had signed in on mobile yet.
    impostor = Doorkeeper::Application.create!(
      name: "Sure Mobile",
      redirect_uri: "https://evil.example/callback",
      scopes: "read_write",
      confidential: false,
      created_at: 3.days.ago
    )
    real = Doorkeeper::Application.create!(
      name: "Sure Mobile",
      redirect_uri: MobileDevice::CALLBACK_URL,
      scopes: "read_write",
      confidential: false,
      created_at: 2.days.ago
    )

    assert_equal real, MobileDevice.shared_oauth_application
    assert_not_equal impostor, MobileDevice.shared_oauth_application
  end

  test "shared_oauth_application creates the real app when only an impostor exists" do
    Doorkeeper::Application.where(name: "Sure Mobile").destroy_all
    impostor = Doorkeeper::Application.create!(
      name: "Sure Mobile",
      redirect_uri: "https://evil.example/callback",
      scopes: "read_write",
      confidential: false
    )

    app = MobileDevice.shared_oauth_application

    assert_not_equal impostor, app
    assert_equal MobileDevice::CALLBACK_URL, app.redirect_uri
  end

  test "inactive users cannot receive new mobile tokens" do
    user = users(:family_member)
    device = user.mobile_devices.create!(
      device_id: "inactive-token-test",
      device_name: "Inactive test device",
      device_type: "ios"
    )
    user.update_column(:active, false)

    assert_no_difference "Doorkeeper::AccessToken.count" do
      assert_raises(User::InactiveError) { device.issue_token! }
    end
  end

  test "issue_token! does not report a genuine persistence failure as an inactive user" do
    user = users(:family_member)
    device = user.mobile_devices.create!(
      device_id: "persistence-failure-test",
      device_name: "Persistence failure test device",
      device_type: "ios"
    )
    assert user.active?

    Doorkeeper::AccessToken.stubs(:create!).raises(ActiveRecord::RecordInvalid.new(Doorkeeper::AccessToken.new))

    assert_raises(ActiveRecord::RecordInvalid) { device.issue_token! }
  end

  test "sign_out! revokes the device's tokens, also expired ones whose refresh token still works" do
    user = users(:family_member)
    device = user.mobile_devices.create!(device_id: "sign-out-test", device_name: "Phone", device_type: "android")
    device.issue_token!
    Doorkeeper::AccessToken.where(mobile_device_id: device.id).update_all(created_at: 31.days.ago)
    other_device = user.mobile_devices.create!(device_id: "other", device_name: "Tablet", device_type: "ios")
    other_device.issue_token!

    device.sign_out!

    assert Doorkeeper::AccessToken.where(mobile_device_id: device.id).all?(&:revoked?)
    assert_not_empty other_device.active_tokens
  end
end
