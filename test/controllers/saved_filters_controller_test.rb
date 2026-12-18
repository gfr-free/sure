require "test_helper"

class SavedFiltersControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in @user = users(:family_admin)
    @saved_filter = @user.saved_filters.create!(
      name: "Streaming",
      filters: { "search" => "stream", "accounts" => [ "Checking Account" ], "merchants" => [ "Netflix" ] }
    )
  end

  test "transactions page offers saved filters" do
    get transactions_url(q: { search: "coffee" })

    assert_response :success
    assert_select "[data-testid=saved-filters-menu] a[href=?]", apply_saved_filter_path(@saved_filter), text: /Streaming/
    assert_select "[data-testid=saved-filters-menu] a[href*=?]", new_saved_filter_path
  end

  test "account and merchant pages offer saved filters for that page" do
    account = accounts(:depository)
    get account_url(account, tab: "activity")
    assert_select "[data-testid=saved-filters-menu] a[href=?]", apply_saved_filter_path(@saved_filter, account_id: account.id)

    merchant = merchants(:netflix)
    get merchant_url(merchant)
    assert_select "[data-testid=saved-filters-menu] a[href=?]", apply_saved_filter_path(@saved_filter, merchant_id: merchant.id)
  end

  test "new dialog lists the current filters" do
    get new_saved_filter_url(q: { search: "coffee", start_date: "2026-01-01" }, return_to: transactions_path)

    assert_response :success
    assert_select "input[name=?][value=?]", "q[search]", "coffee"
    assert_select "select[name=?] option[value=fixed][selected]", "saved_filter[date_range]"
  end

  test "creates a saved filter for the current user and returns to the page" do
    assert_difference -> { @user.saved_filters.count } do
      post saved_filters_url, params: {
        saved_filter: { name: "Coffee", date_range: "last_30_days" },
        q: { search: "coffee", categories: [ "Food & Drink" ], start_date: "2026-01-01", budget_id: "x" },
        return_to: transactions_path(q: { search: "coffee" })
      }
    end

    saved = @user.saved_filters.find_by!(name: "Coffee")
    assert_equal({ "search" => "coffee", "categories" => [ "Food & Drink" ] }, saved.filters)
    assert_equal "last_30_days", saved.date_range
    assert_redirected_to transactions_path(q: { search: "coffee" })
  end

  test "create ignores an off-site return path" do
    post saved_filters_url, params: {
      saved_filter: { name: "Coffee", date_range: "none" },
      q: { search: "coffee" },
      return_to: "https://example.com/phish"
    }

    assert_redirected_to transactions_path
  end

  test "create re-renders the dialog on errors" do
    assert_no_difference -> { SavedFilter.count } do
      post saved_filters_url, params: { saved_filter: { name: "streaming", date_range: "none" }, q: { search: "x" } }
    end

    assert_response :unprocessable_entity
  end

  test "update renames and can replace the filters" do
    patch saved_filter_url(@saved_filter), params: {
      saved_filter: { name: "Video", date_range: "none" },
      q: { search: "video" },
      replace_filters: "1"
    }

    assert_redirected_to transactions_path
    @saved_filter.reload
    assert_equal "Video", @saved_filter.name
    assert_equal({ "search" => "video" }, @saved_filter.filters)
  end

  test "update keeps the filters unless asked to replace them" do
    patch saved_filter_url(@saved_filter), params: { saved_filter: { name: "Video", date_range: "none" }, q: { search: "video" } }

    assert_equal "stream", @saved_filter.reload.filters["search"]
  end

  test "a failed edit keeps the replacement ticked and does not show it as stored" do
    @user.saved_filters.create!(name: "Taken", filters: { "search" => "x" })

    patch saved_filter_url(@saved_filter), params: {
      saved_filter: { name: "Taken", date_range: "none" },
      q: { search: "video" },
      replace_filters: "1"
    }

    assert_response :unprocessable_entity
    assert_select "input[type=checkbox][name=replace_filters][checked]"
    assert_select "input[type=hidden][name=?][value=?]", "q[search]", "video"
    assert_select "li", text: /stream/
    assert_equal "stream", @saved_filter.reload.filters["search"]
  end

  test "destroys a saved filter" do
    assert_difference -> { SavedFilter.count }, -1 do
      delete saved_filter_url(@saved_filter)
    end
  end

  test "applies on the transactions page" do
    get apply_saved_filter_url(@saved_filter)

    assert_redirected_to transactions_path(q: @saved_filter.filters)
    assert_nil flash[:notice]
  end

  test "applies on an account page without the account filter" do
    account = accounts(:depository)

    get apply_saved_filter_url(@saved_filter, account_id: account.id)

    assert_redirected_to account_path(account, tab: "activity", q: { "search" => "stream", "merchants" => [ "Netflix" ] })
    assert_match "Account", flash[:notice]
  end

  test "applies on a merchant page without the merchant filter" do
    merchant = merchants(:netflix)

    get apply_saved_filter_url(@saved_filter, merchant_id: merchant.id)

    assert_redirected_to merchant_path(merchant, q: { "search" => "stream", "accounts" => [ "Checking Account" ] })
    assert_match "Merchant", flash[:notice]
  end

  test "cannot see, change or apply another user's saved filter" do
    other = users(:family_member).saved_filters.create!(name: "Private", filters: { "search" => "secret" })

    get edit_saved_filter_url(other)
    assert_response :not_found

    patch saved_filter_url(other), params: { saved_filter: { name: "Taken" } }
    assert_response :not_found

    delete saved_filter_url(other)
    assert_response :not_found

    get apply_saved_filter_url(other)
    assert_response :not_found

    get saved_filters_url
    assert_select "li", text: /Private/, count: 0
    assert_equal "Private", other.reload.name
  end

  test "apply refuses an account the user cannot access" do
    foreign_account = families(:empty).accounts.create!(
      name: "Other family", balance: 0, currency: "USD", accountable: Depository.new
    )

    get apply_saved_filter_url(@saved_filter, account_id: foreign_account.id)

    assert_response :not_found
  end
end
