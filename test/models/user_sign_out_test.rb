require "test_helper"

class UserSignOutTest < ActiveSupport::TestCase
  setup do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
    @user = users(:family_member)
    @user.sessions.destroy_all
    @current = @user.sessions.create!
    @other = @user.sessions.create!
  end

  teardown do
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
  end

  test "sign_out_other_sessions! keeps the current session and ends the rest" do
    device = @user.mobile_devices.create!(device_id: "phone-1", device_name: "Phone", device_type: "ios")
    device.issue_token!
    orphan_token = Doorkeeper::AccessToken.create!(
      application: MobileDevice.shared_oauth_application,
      resource_owner_id: @user.id,
      expires_in: 30.days.to_i,
      scopes: "read_write",
      use_refresh_token: true
    )

    counts = @user.sign_out_other_sessions!(current_session: @current)

    assert_equal({ sessions: 1, app_tokens: 2 }, counts)
    assert Session.exists?(@current.id)
    assert_not Session.exists?(@other.id)
    assert_empty device.active_tokens
    assert orphan_token.reload.revoked?
  end

  test "sign_out_other_sessions! leaves MCP and other OAuth clients alone" do
    mcp_app = Doorkeeper::Application.create!(name: "MCP client", redirect_uri: "https://client.example.com/callback", scopes: "read")
    mcp_token = Doorkeeper::AccessToken.create!(application: mcp_app, resource_owner_id: @user.id, scopes: "read")
    api_key = ApiKey.create!(user: @user, name: "Script", scopes: [ "read" ], display_key: "test_ro_#{SecureRandom.hex(8)}", source: "mobile")

    @user.sign_out_other_sessions!(current_session: @current)

    assert_not mcp_token.reload.revoked?
    assert_nil api_key.reload.revoked_at
  end

  test "sign_out_other_sessions! leaves other users alone" do
    other_user_session = users(:family_admin).sessions.create!

    @user.sign_out_other_sessions!(current_session: @current)

    assert Session.exists?(other_user_session.id)
  end

  test "sign_out_other_sessions! refuses a session of another user" do
    assert_raises(ArgumentError) do
      @user.sign_out_other_sessions!(current_session: users(:family_admin).sessions.create!)
    end
    assert Session.exists?(@other.id)
  end

  test "sign_out_other_sessions! revokes the mobile app's unexchanged authorization codes only" do
    mobile_grant = create_grant(MobileDevice.shared_oauth_application)
    other_app = Doorkeeper::Application.create!(name: "MCP client", redirect_uri: "https://client.example.com/callback", scopes: "read")
    other_grant = create_grant(other_app)

    @user.sign_out_other_sessions!(current_session: @current)

    assert mobile_grant.reload.revoked?
    assert_not other_grant.reload.revoked?
  end

  private

    def create_grant(application)
      Doorkeeper::AccessGrant.create!(
        application: application,
        resource_owner_id: @user.id,
        redirect_uri: application.redirect_uri,
        expires_in: 600,
        scopes: application.scopes.to_s
      )
    end
end
