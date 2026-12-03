require "test_helper"

class AccountsHelperTest < ActionView::TestCase
  include AccountsHelper

  setup do
    @user = users(:family_admin)
    Current.session = @user.sessions.create!
    @family = @user.family
  end

  teardown { Current.session = nil }

  test "a sidebar logo's wrapper id stays the same through the day, as its stored logo's URL does" do
    account = accounts(:depository)
    account.logo.attach(io: file_fixture("square-placeholder.png").open, filename: "logo.png", content_type: "image/png")
    ActiveStorage.stubs(:urls_expire_in).returns(7.days)

    first_url = first_id = nil
    travel_to Time.zone.local(2026, 11, 10, 9) do
      first_url, first_id = account.logo_url, sidebar_logo_wrapper_id("asset_depository", account, "#000")

      travel 8.hours
      assert_equal first_url, Account.find(account.id).logo_url
      assert_equal first_id, sidebar_logo_wrapper_id("asset_depository", Account.find(account.id), "#000")
    end

    account.logo.attach(io: file_fixture("profile_image.png").open, filename: "other.png", content_type: "image/png")
    assert_not_equal first_id, sidebar_logo_wrapper_id("asset_depository", account.reload, "#000"), "another image is another logo"
  end

  # A kept logo keeps the URL it was rendered with. One that hasn't loaded yet
  # (in a closed group) must not be kept past that URL's expiry.
  test "a sidebar logo's wrapper id changes from one day to the next where stored logo URLs expire" do
    account = accounts(:depository)
    account.logo.attach(io: file_fixture("square-placeholder.png").open, filename: "logo.png", content_type: "image/png")
    ActiveStorage.stubs(:urls_expire_in).returns(7.days)

    travel_to Time.zone.local(2026, 11, 10, 9) do
      morning = sidebar_logo_wrapper_id("asset_depository", Account.find(account.id), "#000")

      travel 8.hours
      assert_equal morning, sidebar_logo_wrapper_id("asset_depository", Account.find(account.id), "#000")

      travel 1.day
      assert_not_equal morning, sidebar_logo_wrapper_id("asset_depository", Account.find(account.id), "#000")
    end
  end

  # The same image uploaded again is a new blob, and the old one is purged: a
  # kept wrapper would point at the purged blob.
  test "a sidebar logo's wrapper id changes when the same image is uploaded again" do
    account = accounts(:depository)
    account.logo.attach(io: file_fixture("square-placeholder.png").open, filename: "logo.png", content_type: "image/png")
    first_id = sidebar_logo_wrapper_id("asset_depository", account.reload, "#000")

    account.logo.attach(io: file_fixture("square-placeholder.png").open, filename: "logo.png", content_type: "image/png")

    assert_not_equal first_id, sidebar_logo_wrapper_id("asset_depository", account.reload, "#000")
  end

  test "sidebar cache key changes with the Brandfetch client id" do
    Setting.stubs(:brand_fetch_client_id).returns(nil)
    without_key = account_sidebar_tabs_cache_key(family: @family, active_tab: "all", mobile: false)

    Setting.stubs(:brand_fetch_client_id).returns("test-client-id")
    with_key = account_sidebar_tabs_cache_key(family: @family, active_tab: "all", mobile: false)

    assert_not_equal without_key, with_key

    Setting.stubs(:brand_fetch_client_id).returns("other-client-id")
    other_key = account_sidebar_tabs_cache_key(family: @family, active_tab: "all", mobile: false)
    assert_not_equal with_key, other_key

    Setting.stubs(:brand_fetch_logo_size).returns(120)
    assert_not_equal other_key, account_sidebar_tabs_cache_key(family: @family, active_tab: "all", mobile: false)
  end

  test "logo caption names where the shown icon comes from" do
    account = accounts(:depository)
    account.update!(institution_domain: "tbank.ru")
    Setting.stubs(:brand_fetch_client_id).returns(nil)
    assert_equal I18n.t("accounts.logo_caption.none"), account_logo_caption(account)

    Setting.stubs(:brand_fetch_client_id).returns("test-client-id")
    assert_equal I18n.t("accounts.logo_caption.brandfetch"), account_logo_caption(account)

    account.logo.attach(io: file_fixture("square-placeholder.png").open, filename: "tbank.ru.png",
                        metadata: { "logo_source" => "yandex", "logo_auto" => true })
    assert_equal I18n.t("accounts.logo_caption.yandex"), account_logo_caption(account)

    account.update!(logo_selection: "brandfetch")
    assert_equal I18n.t("accounts.logo_caption.brandfetch"), account_logo_caption(account)
  end

  test "sidebar cache key changes with the account order" do
    @user.update!(default_account_order: "name_asc")
    name_key = sidebar_key

    @user.update!(default_account_order: "balance_desc")

    assert_not_equal name_key, sidebar_key
  end

  test "sidebar cache key changes when the manual order changes" do
    @user.update!(default_account_order: "manual")
    before = sidebar_key

    @user.update_manual_account_order("depository", [ accounts(:connected).id, accounts(:depository).id ])

    assert_not_equal before, sidebar_key
  end

  test "sidebar cache key changes the next day" do
    before = sidebar_key

    travel 1.day do
      assert_not_equal before, sidebar_key
    end
  end

  test "sidebar cache key changes when a provider link is removed" do
    link = AccountProvider.create!(account: accounts(:depository), provider: plaid_accounts(:one))
    before = sidebar_key

    link.destroy!

    assert_not_equal before, sidebar_key
  end

  test "a sidebar group's cache key stays the same when another group's account changes" do
    before = group_key

    accounts(:credit_card).update!(balance: 4321)

    assert_equal before, group_key
  end

  test "a sidebar group's cache key changes with what its rows show" do
    account = accounts(:depository)
    changes = {
      balance: -> { account.update!(balance: account.balance + 1) },
      name: -> { account.update!(name: "Renamed checking") },
      subtype: -> { account.update!(subtype: "savings") },
      syncing: -> { account.syncs.create!(status: "syncing") },
      shared: -> { account.account_shares.any? ? account.account_shares.destroy_all : AccountShare.create!(account: account, user: users(:family_member), permission: "read_only") },
      logo: -> { account.logo.attach(io: file_fixture("square-placeholder.png").open, filename: "logo.png", content_type: "image/png") },
      sparkline: -> { account.balances.first.touch }
    }

    changes.each do |input, change|
      before = group_key
      change.call
      assert_not_equal before, group_key, "#{input} did not change the key"
    end
  end

  test "a sidebar group's cache key changes with how the group is shown" do
    group = depository_group
    base = { mobile: false, all_tab: false, sortable: false, open: nil }
    key = accountable_group_cache_key(group, **base)

    %i[mobile all_tab sortable].each do |option|
      assert_not_equal key, accountable_group_cache_key(group, **base, option => true), "#{option} did not change the key"
    end
    assert_not_equal key, accountable_group_cache_key(group, **base, open: true)
  end

  test "a sidebar group's cache key changes when one of its accounts is open" do
    before = group_key

    request.path = "/accounts/#{accounts(:depository).id}"

    assert_not_equal before, group_key
    request.path = "/accounts/#{accounts(:credit_card).id}"
    assert_equal before, group_key
  end

  test "a sidebar group's cache key changes with the user's settings" do
    before = group_key
    @user.update!(preferences: (@user.preferences || {}).merge("always_expanded_account_groups" => [ "depository" ]))
    expanded = group_key
    assert_not_equal before, expanded

    I18n.with_locale(:de) { assert_not_equal expanded, group_key }
    travel(1.day) { assert_not_equal expanded, group_key }
  end

  private
    def sidebar_key
      account_sidebar_tabs_cache_key(family: @user.family, active_tab: "all", mobile: false)
    end

    def depository_group
      @sidebar_sparkline_versions = nil
      @accountable_group_rows_digests = nil
      Family.find(@family.id).balance_sheet.account_groups.find { |group| group.accountable_type.name == "Depository" }
    end

    def group_key
      accountable_group_cache_key(depository_group, mobile: false, all_tab: false, sortable: false, open: nil)
    end
end
