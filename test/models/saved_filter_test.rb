require "test_helper"

class SavedFilterTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
  end

  test "keeps only known filter keys with string values" do
    filters = SavedFilter.filters_from(
      "search" => " coffee ",
      "categories" => [ "Food & Drink", "", "Food & Drink" ],
      "budget_id" => "abc",
      "page" => "3",
      "tags" => [ { "nested" => "x" } ],
      "amount_operator" => "less"
    )

    assert_equal({ "search" => "coffee", "categories" => [ "Food & Drink" ] }, filters)
  end

  test "keeps the account scope of a drill-down" do
    filters = SavedFilter.filters_from("account_ids" => [ "a1", "b2" ], "active_accounts_only" => "false", "types" => [ "expense" ])

    assert_equal({ "account_ids" => [ "a1", "b2" ], "active_accounts_only" => "false", "types" => [ "expense" ] }, filters)

    saved = @user.saved_filters.create!(name: "Drill-down", filters: filters)
    query, ignored = saved.query_for(:account)
    assert_equal({ "types" => [ "expense" ] }, query)
    assert_equal %w[account_ids active_accounts_only], ignored.sort
    assert_empty saved.query_for(:transactions).last
  end

  test "names are unique per user regardless of case" do
    @user.saved_filters.create!(name: "Groceries", filters: { "search" => "market" })
    duplicate = @user.saved_filters.new(name: "groceries", filters: { "search" => "shop" })

    assert_not duplicate.valid?
    assert users(:family_member).saved_filters.new(name: "Groceries", filters: { "search" => "shop" }).valid?
  end

  test "needs a filter or a relative date range" do
    assert_not @user.saved_filters.new(name: "Empty", filters: {}).valid?
    assert @user.saved_filters.new(name: "This month", filters: {}, date_range: "current_month").valid?
  end

  test "drops dates unless the range is fixed" do
    filters = { "search" => "rent", "start_date" => "2026-01-01", "end_date" => "2026-01-31" }

    fixed = @user.saved_filters.create!(name: "Fixed", filters: filters, date_range: "fixed")
    assert_equal "2026-01-01", fixed.filters["start_date"]

    relative = @user.saved_filters.create!(name: "Relative", filters: filters, date_range: "last_month")
    assert_not relative.filters.key?("start_date")

    none = @user.saved_filters.create!(name: "None", filters: filters, date_range: "none")
    assert_equal({ "search" => "rent" }, none.filters)
  end

  test "fixed without dates becomes no date range" do
    saved = @user.saved_filters.create!(name: "No dates", filters: { "search" => "rent" }, date_range: "fixed")

    assert_equal "none", saved.date_range
  end

  test "relative ranges resolve against today" do
    saved = @user.saved_filters.create!(name: "Month", filters: { "search" => "rent" }, date_range: "current_month")

    travel_to Date.new(2026, 3, 15) do
      assert_equal "2026-03-01", saved.query["start_date"]
      assert_equal "2026-03-15", saved.query["end_date"]
    end
  end

  test "query_for leaves out filters a page does not have" do
    saved = @user.saved_filters.create!(name: "Mixed", filters: {
      "search" => "rent", "accounts" => [ "Checking Account" ], "merchants" => [ "Netflix" ], "ai_status" => [ "enriched" ]
    })

    query, ignored = saved.query_for(:account)
    assert_equal({ "search" => "rent", "merchants" => [ "Netflix" ] }, query)
    assert_equal %w[accounts ai_status], ignored

    query, ignored = saved.query_for(:merchant)
    assert_equal({ "search" => "rent", "accounts" => [ "Checking Account" ] }, query)
    assert_equal %w[merchants ai_status], ignored

    _, ignored = saved.query_for(:transactions)
    assert_empty ignored
  end

  test "query_for keeps the filters a report has" do
    saved = @user.saved_filters.create!(name: "Report mix", filters: {
      "search" => "rent", "accounts" => [ "Checking Account" ], "tags" => [ "Travel" ], "types" => [ "expense" ]
    })

    query, ignored = saved.query_for(:reports)
    assert_equal({ "accounts" => [ "Checking Account" ], "tags" => [ "Travel" ] }, query)
    assert_equal %w[search types], ignored
  end

  test "limits saved filters per user" do
    SavedFilter::MAX_PER_USER.times { |i| @user.saved_filters.create!(name: "Filter #{i}", filters: { "search" => i.to_s }) }

    extra = @user.saved_filters.new(name: "One more", filters: { "search" => "x" })
    assert_not extra.valid?
    assert extra.errors.of_kind?(:base, :limit_reached)
  end

  test "rejects oversized filters" do
    saved = @user.saved_filters.new(name: "Big", filters: { "search" => "x" * (SavedFilter::MAX_FILTERS_BYTES + 1) })

    assert_not saved.valid?
    assert saved.errors.of_kind?(:filters, :too_long)
  end
end
