require "test_helper"

class Settings::SecuritiesControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in users(:family_admin) }

  test "shows encryption warning when self-hosted and encryption is not configured" do
    Rails.configuration.stubs(:app_mode).returns("self_hosted".inquiry)
    ActiveRecordEncryptionConfig.stubs(:ready?).returns(false)

    get settings_security_url

    assert_response :success
    assert_includes response.body, I18n.t("settings.securities.show.encryption_warning.title")
    assert_select 'a[href=?][target="_blank"][rel="noopener noreferrer"]',
                  "https://github.com/we-promise/sure/blob/main/docs/hosting/docker.md#encrypting-sensitive-data",
                  count: 1
  end

  test "hides encryption warning when encryption is configured" do
    Rails.configuration.stubs(:app_mode).returns("self_hosted".inquiry)
    ActiveRecordEncryptionConfig.stubs(:ready?).returns(true)

    get settings_security_url

    assert_response :success
    assert_not_includes response.body, I18n.t("settings.securities.show.encryption_warning.title")
  end

  test "hides encryption warning when only runtime-generated keys are available" do
    # Regression test for issue #3142: self-hosted installs relying on the
    # SECRET_KEY_BASE auto-generation fallback (explicitly_configured? false,
    # runtime_configured? true) must NOT see the "not configured" warning.
    Rails.configuration.stubs(:app_mode).returns("self_hosted".inquiry)
    ActiveRecordEncryptionConfig.stubs(:explicitly_configured?).returns(false)
    ActiveRecordEncryptionConfig.stubs(:runtime_configured?).returns(true)

    get settings_security_url

    assert_response :success
    assert_not_includes response.body, I18n.t("settings.securities.show.encryption_warning.title")
    assert_select 'a[href=?][target="_blank"][rel="noopener noreferrer"]',
                  "https://github.com/we-promise/sure/blob/main/docs/hosting/docker.md#encrypting-sensitive-data",
                  count: 0
  end

  test "does not show encryption warning in managed mode" do
    Rails.configuration.stubs(:app_mode).returns("managed".inquiry)

    get settings_security_url

    assert_response :success
    assert_not_includes response.body, I18n.t("settings.securities.show.encryption_warning.title")
    assert_select 'a[href=?][target="_blank"][rel="noopener noreferrer"]',
                  "https://github.com/we-promise/sure/blob/main/docs/hosting/docker.md#encrypting-sensitive-data",
                  count: 0
  end

  test "warns when encryption keys are auto-derived from a known compromised secret" do
    Rails.configuration.stubs(:app_mode).returns("self_hosted".inquiry)
    ActiveRecordEncryptionConfig.stubs(:ready?).returns(true)
    ActiveRecordEncryptionConfig.stubs(:explicitly_configured?).returns(false)
    ActiveRecordEncryptionConfig.stubs(:using_known_compromised_secret_key_base?).returns(true)

    get settings_security_url

    assert_response :success
    assert_includes response.body, I18n.t("settings.securities.show.compromised_secret_warning.title")
    assert_includes response.body, "security:rotate_setting_secrets"
  end

  # Explicit keys are not derived from SECRET_KEY_BASE, so the banner's
  # "encryption keys are not actually secret" does not apply to them.
  test "hides compromised secret warning when encryption keys are set explicitly" do
    Rails.configuration.stubs(:app_mode).returns("self_hosted".inquiry)
    ActiveRecordEncryptionConfig.stubs(:ready?).returns(true)
    ActiveRecordEncryptionConfig.stubs(:explicitly_configured?).returns(true)
    ActiveRecordEncryptionConfig.stubs(:using_known_compromised_secret_key_base?).returns(true)

    get settings_security_url

    assert_response :success
    assert_not_includes response.body, I18n.t("settings.securities.show.compromised_secret_warning.title")
  end

  test "hides compromised secret warning when encryption is not configured at all" do
    # The "not configured" warning takes priority; don't show both.
    Rails.configuration.stubs(:app_mode).returns("self_hosted".inquiry)
    ActiveRecordEncryptionConfig.stubs(:ready?).returns(false)
    ActiveRecordEncryptionConfig.stubs(:using_known_compromised_secret_key_base?).returns(true)

    get settings_security_url

    assert_response :success
    assert_not_includes response.body, I18n.t("settings.securities.show.compromised_secret_warning.title")
  end

  test "hides compromised secret warning when keys are not derived from the known value" do
    Rails.configuration.stubs(:app_mode).returns("self_hosted".inquiry)
    ActiveRecordEncryptionConfig.stubs(:ready?).returns(true)
    ActiveRecordEncryptionConfig.stubs(:using_known_compromised_secret_key_base?).returns(false)

    get settings_security_url

    assert_response :success
    assert_not_includes response.body, I18n.t("settings.securities.show.compromised_secret_warning.title")
  end

  test "does not show compromised secret warning in managed mode" do
    Rails.configuration.stubs(:app_mode).returns("managed".inquiry)
    ActiveRecordEncryptionConfig.stubs(:using_known_compromised_secret_key_base?).returns(true)

    get settings_security_url

    assert_response :success
    assert_not_includes response.body, I18n.t("settings.securities.show.compromised_secret_warning.title")
  end

  test "the disable-MFA control asks for the password" do
    user = users(:family_admin)
    user.setup_mfa!
    user.enable_mfa!

    get settings_security_url

    assert_response :success
    assert_select "form[action=?][method=?]", disable_mfa_path, "post" do
      assert_select "input[type=password][name=?]", "password"
      assert_select "input[type=hidden][name=otp_fingerprint][value=?]", user.otp_fingerprint
      assert_not_includes response.body, user.otp_secret
    end
  end

  test "a user without a local password is told MFA lives with their provider" do
    identity = oidc_identities(:sso_only_identity)
    OmniAuth.config.mock_auth[:openid_connect] = OmniAuth::AuthHash.new(
      provider: identity.provider,
      uid: identity.uid,
      info: { email: identity.user.email, name: identity.user.display_name },
      extra: { raw_info: { iss: identity.issuer } },
      credentials: {}
    )
    get "/auth/openid_connect/callback"

    get settings_security_url

    assert_response :success
    assert_includes response.body, I18n.t("settings.securities.show.mfa_sso_only")
    assert_select "a[href=?]", new_mfa_path, count: 0
  ensure
    OmniAuth.config.mock_auth[:openid_connect] = nil
  end

  test "lists signed-in browsers and devices with a shortened IP address" do
    user = users(:family_admin)
    current_session = user.sessions.order(created_at: :desc).first
    # The browser details are captured from the request on create, so they
    # are set afterwards here.
    other = user.sessions.create!
    other.update!(
      user_agent: "Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0",
      ip_address: "203.0.113.42"
    )
    MobileDevice.instance_variable_set(:@shared_oauth_application, nil)
    device = user.mobile_devices.create!(device_id: "phone-1", device_name: "Work phone", device_type: "android", os_version: "15")
    device.issue_token!

    get settings_security_url

    assert_response :success
    assert_select "#sign-ins" do
      assert_select "p", text: I18n.t("settings.sign_ins.session_title", browser: "Firefox", os: "Linux")
      assert_select "p", text: I18n.t("settings.sign_ins.ip_network", network: "203.0.113.0/24")
      assert_select "p", text: "Work phone"
      assert_select "form[action=?]", settings_session_path(other)
      assert_select "form[action=?]", settings_mobile_device_path(device)
      assert_select "form[action=?]", settings_session_path(current_session), count: 0
    end
    assert_not_includes response.body, "203.0.113.42"
    assert_select "form[action=?]", destroy_others_settings_sessions_path
  end

  test "hides the sign-in list on the shared demo family" do
    Settings::SecuritiesController.any_instance.stubs(:demo_family_mfa_restricted?).returns(true)

    get settings_security_url

    assert_response :success
    assert_select "#sign-ins", count: 0
  end
end
