require "test_helper"

class Category::MergerTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @family = families(:dylan_family)
    @other_family = families(:empty)
  end

  test "merge only reassigns and deletes categories inside the current family" do
    target = create_category(@family, "Cross Family Merge Target")
    source = create_category(@family, "Cross Family Merge Source")
    source_child = create_category(@family, "Cross Family Merge Child", parent: source)
    transaction = create_transaction_for(@family, source)
    budget = create_budget(@family, 1.month.from_now.to_date.beginning_of_month)
    target_budget_category = create_budget_category(budget, target, 8)
    source_budget_category = create_budget_category(budget, source, 12)

    other_target = create_category(@other_family, target.name)
    other_source = create_category(@other_family, source.name)
    other_child = create_category(@other_family, source_child.name, parent: other_source)
    other_transaction = create_transaction_for(@other_family, other_source)
    other_budget = create_budget(@other_family, 1.month.from_now.to_date.beginning_of_month)
    other_source_budget_category = create_budget_category(other_budget, other_source, 30)

    other_family_snapshot = -> {
      {
        target_exists: Category.exists?(other_target.id),
        source_exists: Category.exists?(other_source.id),
        child_parent_id: other_child.reload.parent_id,
        transaction_category_id: other_transaction.reload.category_id,
        source_budgeted_spending: other_source_budget_category.reload.budgeted_spending
      }
    }

    assert_no_changes other_family_snapshot do
      merger = Category::Merger.new(
        family: @family,
        target_category: target,
        source_categories: [ source ]
      )

      assert merger.merge!
    end

    assert_equal target.id, transaction.reload.category_id
    assert_equal target.id, source_child.reload.parent_id
    assert_equal 20.to_d, target_budget_category.reload.budgeted_spending
    assert_not BudgetCategory.exists?(source_budget_category.id)
    assert_not Category.exists?(source.id)
  end

  test "merging categories invalidates entries_cache_version" do
    target = create_category(@family, "Cache Merge Target")
    source = create_category(@family, "Cache Merge Source")
    transaction = create_transaction_for(@family, source)

    before = @family.reload.entries_cache_version

    travel 1.second do
      merger = Category::Merger.new(
        family: @family,
        target_category: target,
        source_categories: [ source ]
      )

      assert merger.merge!
    end

    assert_equal target.id, transaction.reload.category_id
    assert_not_equal before, @family.reload.entries_cache_version
  end

  test "merging keeps the save-up shares of both lines" do
    target = create_category(@family, "Save Up Merge Target")
    source = create_category(@family, "Save Up Merge Source")
    budget = create_budget(@family, 1.month.from_now.to_date.beginning_of_month)
    target_budget_category = create_budget_category(budget, target, 0)
    target_budget_category.update_budgeted_spending!(80, save_up_amount: 50)
    create_budget_category(budget, source, 0).update_budgeted_spending!(40, save_up_amount: 30)

    assert Category::Merger.new(family: @family, target_category: target, source_categories: [ source ]).merge!

    target_budget_category.reload
    assert_equal 120.to_d, target_budget_category.budgeted_spending
    assert_equal 80.to_d, target_budget_category.save_up_amount
  end

  test "bills follow the merged category and their budgets are refreshed" do
    target = create_category(@family, "Bill Merge Target")
    source = create_category(@family, "Bill Merge Source")
    bill = @family.recurring_transactions.create!(name: "Car insurance", amount: 1200, currency: "USD", expected_day_of_month: 15,
      last_occurrence_date: 11.months.ago.to_date, next_expected_date: 1.month.from_now.to_date, status: "active", manual: true, category: source)
    bill.update_column(:save_up, true)

    assert_enqueued_with(job: SaveUpRefreshJob, args: [ @family ]) do
      assert Category::Merger.new(family: @family, target_category: target, source_categories: [ source ]).merge!
    end

    assert_equal target.id, bill.reload.category_id
  end

  private
    def create_category(family, name, parent: nil)
      family.categories.create!(
        name: name,
        color: "#000000",
        lucide_icon: "shapes",
        parent: parent
      )
    end

    def create_transaction_for(family, category)
      transaction = Transaction.create!(category: category)
      Entry.create!(
        account: account_for(family),
        entryable: transaction,
        name: "#{category.name} transaction",
        date: Date.current,
        amount: 10,
        currency: family.currency || "USD"
      )

      transaction
    end

    def account_for(family)
      family.accounts.first || family.accounts.create!(
        accountable: Depository.create!(subtype: "checking"),
        name: "#{family.name} Checking",
        balance: 0,
        currency: family.currency || "USD"
      )
    end

    def create_budget(family, start_date)
      family.budgets.create!(
        start_date: start_date,
        end_date: start_date.end_of_month,
        currency: family.currency || "USD"
      )
    end

    def create_budget_category(budget, category, budgeted_spending)
      budget.budget_categories.create!(
        category: category,
        budgeted_spending: budgeted_spending,
        currency: budget.currency
      )
    end
end
