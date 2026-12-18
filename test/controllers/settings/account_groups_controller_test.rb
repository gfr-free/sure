require "test_helper"

class Settings::AccountGroupsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    @user.update!(preferences: @user.preferences.merge("preview_features_enabled" => true))
    @account = accounts(:depository)
    @account.update!(custom_group: "Savings")
    sign_in @user
  end

  test "settings page lists the custom groups with their actions" do
    get settings_appearance_path

    assert_response :success
    assert_select "#account_group_#{group.token}", text: /Savings/
    assert_select "a[href='#{edit_settings_account_group_path(group)}']"
  end

  test "edit shows the rename form" do
    get edit_settings_account_group_path(group)

    assert_response :success
    assert_select "input[name='account_group[name]'][value='Savings']"
  end

  test "update renames the group" do
    patch settings_account_group_path(group), params: { account_group: { name: "Emergency fund" } }

    assert_redirected_to settings_appearance_path
    assert_equal "Emergency fund", @account.reload.custom_group
  end

  test "update with a blank name shows an error" do
    patch settings_account_group_path(group), params: { account_group: { name: " " } }

    assert_response :unprocessable_entity
    assert_equal "Savings", @account.reload.custom_group
  end

  test "a rejected rename stays in the modal frame" do
    patch settings_account_group_path(group), params: { account_group: { name: " " } }, headers: { "Turbo-Frame" => "modal" }

    assert_response :unprocessable_entity
    assert_select "turbo-frame#modal", text: /#{I18n.t("account_custom_group.errors.blank")}/
    assert_select "turbo-frame#modal form:not([data-turbo-frame])"
  end

  test "a rename from the modal frame leaves it with a full-page visit" do
    patch settings_account_group_path(group), params: { account_group: { name: "Emergency fund" } }, headers: { "Turbo-Frame" => "modal" }

    assert_response :success
    assert_select "turbo-frame#modal turbo-stream[action=redirect][target=?]", settings_appearance_path
    assert_equal I18n.t("settings.account_groups.update.success", name: "Emergency fund"), flash[:notice]
    assert_equal "Emergency fund", @account.reload.custom_group
  end

  test "a dissolve that changes no account is not reported as done" do
    AccountCustomGroup.any_instance.stubs(:dissolve).returns(false)

    delete settings_account_group_path(group)

    assert_redirected_to settings_appearance_path
    assert_equal I18n.t("accounts.not_authorized"), flash[:alert]
    assert_nil flash[:notice]
  end

  test "destroy dissolves the group" do
    delete settings_account_group_path(group)

    assert_redirected_to settings_appearance_path
    assert_nil @account.reload.custom_group
  end

  test "a group shared without full access can't be changed" do
    accounts(:credit_card).update!(custom_group: "Cards")
    member = users(:family_member)
    member.update!(preferences: member.preferences.merge("preview_features_enabled" => true))
    sign_in member
    token = AccountCustomGroup.all_for(member).find { |g| g.name == "Cards" }.token

    delete settings_account_group_path(token)

    assert_redirected_to settings_appearance_path
    assert_equal "Cards", accounts(:credit_card).reload.custom_group
  end

  test "unknown or inaccessible groups are not found" do
    accounts(:investment).update!(custom_group: "Private")
    member = users(:family_member)
    member.update!(preferences: member.preferences.merge("preview_features_enabled" => true))
    sign_in member
    token = AccountCustomGroup.all_for(@user).find { |g| g.name == "Private" }.token

    patch settings_account_group_path(token), params: { account_group: { name: "Mine" } }

    assert_response :not_found
    assert_equal "Private", accounts(:investment).reload.custom_group
  end

  test "requires preview features" do
    @user.update!(preferences: @user.preferences.merge("preview_features_enabled" => false))

    delete settings_account_group_path(group)

    assert_redirected_to root_path
    assert_equal "Savings", @account.reload.custom_group
  end

  private
    def group
      AccountCustomGroup.all_for(@user).sole
    end
end
