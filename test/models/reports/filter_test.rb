require "test_helper"

class Reports::FilterTest < ActiveSupport::TestCase
  include EntriesTestHelper

  setup do
    @family = families(:dylan_family)
    @user = users(:family_admin)
  end

  test "reads the filter menu's q parameters" do
    filter = from_params(q: { accounts: [ "Checking Account" ], tags: [ "Travel", " ", "Travel" ], search: "ignored" })

    assert_equal({ "accounts" => [ "Checking Account" ], "tags" => [ "Travel" ] }, filter.to_params)
    assert filter.accounts?
    assert filter.transaction_filters?
  end

  test "turns the old parameters into names" do
    tag = @family.tags.create!(name: "Legacy tag")
    category = categories(:food_and_drink)

    filter = from_params(filter_tag_ids: [ tag.id, "not-a-uuid" ], filter_category_id: category.id,
                         filter_account_id: accounts(:depository).id)

    assert_equal [ tag.name ], filter.values["tags"]
    assert_equal [ category.name ], filter.values["categories"]
    assert_equal [ accounts(:depository).id ], filter.values["account_ids"]
  end

  test "ignores another family's tag and category ids" do
    foreign_tag = families(:empty).tags.create!(name: "Foreign")
    foreign_category = families(:empty).categories.create!(name: "Foreign category", color: "#000000")

    filter = from_params(filter_tag_ids: [ foreign_tag.id ], filter_category_id: foreign_category.id)

    refute filter.any?
  end

  test "ignores values that are not strings" do
    filter = from_params(q: { tags: [ { "x" => "y" }, 1 ], accounts: "Checking Account" })

    assert_equal({ "accounts" => [ "Checking Account" ] }, filter.to_params)
  end

  test "account_ids only names accounts the member can see" do
    foreign = families(:empty).accounts.create!(name: accounts(:depository).name, balance: 0, currency: "USD", accountable: Depository.new)

    filter = from_params(q: { accounts: [ accounts(:depository).name ], account_ids: [ accounts(:depository).id, foreign.id ] })

    assert_equal [ accounts(:depository).id ], filter.account_ids
  end

  test "apply narrows transactions like the transactions page" do
    merchant = @family.merchants.create!(name: "Filter merchant")
    kept = create_transaction(account: accounts(:depository), name: "Kept", merchant: merchant)
    create_transaction(account: accounts(:depository), name: "Other merchant")
    create_transaction(account: accounts(:credit_card), name: "Other account", merchant: merchant)

    filter = from_params(q: { accounts: [ accounts(:depository).name ], merchants: [ merchant.name ] })

    assert_equal [ kept.entryable_id ], filter.apply(@family.transactions).pluck(:id)
  end

  test "trades follow the account filter and drop out with any other filter" do
    trades = @family.trades.joins(entry: :account)

    assert_equal trades.where(accounts: { id: accounts(:investment).id }).count,
                 from_params(q: { account_ids: [ accounts(:investment).id ] }).apply_to_trades(trades).count
    assert_equal 0, from_params(q: { tags: [ "Anything" ] }).apply_to_trades(trades).count
  end

  test "the cache key follows the values, not their order" do
    assert_equal from_params(q: { tags: %w[B A] }).cache_key, from_params(q: { tags: %w[A B] }).cache_key
    refute_equal from_params(q: { tags: %w[A] }).cache_key, from_params(q: { tags: %w[B] }).cache_key
  end

  private
    def from_params(hash)
      Reports::Filter.from_params(ActionController::Parameters.new(hash), family: @family, user: @user)
    end
end
