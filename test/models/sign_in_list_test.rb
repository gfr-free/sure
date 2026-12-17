require "test_helper"

class SignInListTest < ActiveSupport::TestCase
  setup do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
    @user = users(:family_member)
    @user.sessions.destroy_all
    @current = @user.sessions.create!
    @other = @user.sessions.create!
  end

  test "lists signed-in web sessions and skips expired ones" do
    expired = @user.sessions.create!
    expired.update_columns(updated_at: (Session::INACTIVITY_TIMEOUT + 1.day).ago)

    list = SignInList.new(user: @user, current_session: @current, actor: @user)

    assert_equal [ @current, @other ].map(&:id).sort, list.sessions.map(&:id).sort
    assert list.current?(@current)
    assert_not list.current?(@other)
    assert list.others_signed_in?
    assert list.can_sign_out?
  end

  test "only the current session means nothing else is signed in" do
    @other.destroy!

    list = SignInList.new(user: @user, current_session: @current, actor: @user)

    assert_not list.others_signed_in?
  end

  test "lists mobile devices whose app still holds a token, also when the access token has expired" do
    signed_in = create_device("phone-1")
    signed_in.issue_token!
    Doorkeeper::AccessToken.where(mobile_device_id: signed_in.id).update_all(created_at: 31.days.ago)

    signed_out = create_device("phone-2")
    signed_out.issue_token!
    signed_out.sign_out!

    list = SignInList.new(user: @user, current_session: @current, actor: @user)

    assert_equal [ signed_in ], list.mobile_devices
    assert_not list.mobile_app_without_device?
  end

  test "flags mobile app tokens that belong to no device" do
    Doorkeeper::AccessToken.create!(
      application: MobileDevice.shared_oauth_application,
      resource_owner_id: @user.id,
      expires_in: 30.days.to_i,
      scopes: "read_write",
      use_refresh_token: true
    )

    list = SignInList.new(user: @user, current_session: @current, actor: @user)

    assert list.mobile_app_without_device?
    assert list.others_signed_in?
  end

  test "lists support sessions of administrators signed in as the user" do
    support_session = users(:sure_support_staff).sessions.create!(
      active_impersonator_session: impersonation_sessions(:in_progress)
    )

    list = SignInList.new(user: @user, current_session: @current, actor: @user)

    assert_equal [ support_session ], list.support_sessions
    assert_not_includes list.sessions, support_session
  end

  test "an administrator signed in as the user cannot sign anything out" do
    admin = users(:sure_support_staff)
    admin_session = admin.sessions.create!(active_impersonator_session: impersonation_sessions(:in_progress))

    list = SignInList.new(user: @user, current_session: admin_session, actor: admin)

    assert_not list.can_sign_out?
    assert_not list.current?(@current)
  end

  teardown do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
  end

  private

    def create_device(device_id)
      @user.mobile_devices.create!(device_id: device_id, device_name: "Phone #{device_id}", device_type: "android")
    end
end
