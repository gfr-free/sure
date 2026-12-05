require "test_helper"

class InviteCodesControllerTest < ActionDispatch::IntegrationTest
  setup do
    Rails.application.config.app_mode.stubs(:self_hosted?).returns(true)
  end
  test "super admin can generate invite codes" do
    sign_in users(:sure_support_staff)

    assert_difference("InviteCode.count") do
      post invite_codes_url, params: {}
    end
  end

  test "non-super-admin cannot generate invite codes" do
    sign_in users(:family_admin)

    assert_no_difference("InviteCode.count") do
      post invite_codes_url, params: {}
    end

    assert_redirected_to root_path
  end

  test "index lists active codes with their expiry and hides expired ones" do
    sign_in users(:sure_support_staff)
    active = InviteCode.create!
    expired = InviteCode.create!(expires_at: 1.day.ago)

    get invite_codes_url

    assert_response :success
    assert_includes response.body, active.display_token
    assert_not_includes response.body, expired.display_token
    assert_select ".invite_code", count: 1
  end
end
