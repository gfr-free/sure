require "test_helper"

class Budget::SaveUpAllocatorTest < ActiveSupport::TestCase
  include EntriesTestHelper

  setup do
    travel_to Date.new(2026, 12, 10)
    @user = users(:family_admin)
    @family = @user.family
    @category = Category.create!(name: "Car insurance", family: @family, color: "#aaaaaa")
  end

  teardown { travel_back }

  test "bootstrapping a month writes the share and turns rollover on" do
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))

    line = line_for(budget_for(Date.new(2026, 12, 1)))

    assert_equal 120, line.budgeted_spending
    assert_equal 120, line.save_up_amount
    assert line.rollover_enabled?
  end

  test "what the user budgeted on top of the share stays when the share changes" do
    series = save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))
    line_for(december).update_budgeted_spending!(170)

    series.update!(amount: 2400)
    Budget::SaveUpAllocator.refresh_for!(@family, user: @user)

    line = line_for(december)
    assert_equal 240, line.save_up_amount
    assert_equal 290, line.budgeted_spending, "the user's 50 on top stay, only Sure's share moves"
  end

  test "turning the switch off takes the share back out and leaves rollover alone" do
    series = save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))
    line_for(december).update_budgeted_spending!(170)

    series.update!(save_up: false)
    Budget::SaveUpAllocator.refresh_for!(@family, user: @user)

    line = line_for(december)
    assert_equal 0, line.save_up_amount
    assert_equal 50, line.budgeted_spending
    assert line.rollover_enabled?
  end

  test "a month that came out short raises the share of the months after it" do
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))
    december.update!(budgeted_spending: 5000)
    line_for(december).update_budgeted_spending!(0)
    Budget::RolloverCalculator.new(family: @family, user: nil).recompute!

    budget_for(Date.new(2027, 1, 1)).update!(budgeted_spending: 5000)
    january = budget_for(Date.new(2027, 1, 1))

    assert_equal BigDecimal("133.34"), line_for(january).save_up_amount
  end

  test "money carried in counts as saved once the month is set up" do
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))
    december.update!(budgeted_spending: 5000)

    # A month nobody set up yet takes no part in the rollover chain, so it
    # starts from nothing saved; the next visit after setting it up counts
    # the carry.
    budget_for(Date.new(2027, 1, 1)).update!(budgeted_spending: 5000)
    line = line_for(budget_for(Date.new(2027, 1, 1)))

    assert_equal 120, line.rolled_over_amount
    assert_equal 120, line.save_up_amount, "1,080 still missing over 9 months"
  end

  test "past months are never rewritten" do
    november = budget_for(Date.new(2026, 11, 1))
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))

    assert_not Budget::SaveUpAllocator.new(november, user: @user).apply!
    assert_equal 0, line_for(november).save_up_amount
  end

  test "nothing is written without a user, or for a budget the user cannot edit" do
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = @family.budgets.create!(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 31), currency: "USD", user: users(:family_member))
    december.sync_budget_categories

    assert_not Budget::SaveUpAllocator.new(december, user: nil).apply!
    assert_not Budget::SaveUpAllocator.new(december, user: @user).apply!, "another member's personal budget is theirs to change"
    assert_equal 0, line_for(december).save_up_amount
  end

  test "the household month holds the same share whichever member opens it" do
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15), account: accounts(:investment))
    member = users(:family_member)

    december = Budget.find_or_bootstrap(@family, start_date: Date.new(2026, 12, 1), user: member, household: true)

    assert_equal 120, line_for(december).save_up_amount
    assert_equal BigDecimal("120"), Budget::SaveUpAllocator.new(december, user: @user).share_for_series(@family.recurring_transactions.find_by(name: "Car insurance"))
  end

  test "a bill on an account left out of reports stays out of the household month" do
    accounts(:investment).update!(exclude_from_reports: true)
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15), account: accounts(:investment))

    assert_equal 0, line_for(budget_for(Date.new(2026, 12, 1))).save_up_amount
  end

  test "a personal budget counts only bills on its owner's accounts" do
    series = save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    member = users(:family_member)
    personal = @family.budgets.create!(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 31), currency: "USD", user: member)
    personal.sync_budget_categories

    assert_not Budget::SaveUpAllocator.new(personal, user: member).apply!
    assert_equal 0, line_for(personal).save_up_amount
    assert_nil Budget::SaveUpAllocator.new(personal, user: member).share_for_series(series)
  end

  test "rollover the user turned off after the share landed stays off" do
    series = save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))
    line_for(december).update!(rollover_enabled: false)

    series.update!(amount: 2400)
    Budget::SaveUpAllocator.refresh_for!(@family, user: @user)

    line = line_for(december)
    assert_equal 240, line.save_up_amount
    assert_not line.rollover_enabled?
  end

  test "a bill without an exchange rate keeps the share it had" do
    series = save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))

    series.update_columns(currency: "EUR")
    ExchangeRate.stubs(:find_or_fetch_rate).returns(nil)
    Budget::SaveUpAllocator.refresh_for!(@family, user: @user)

    assert_equal 120, line_for(december).save_up_amount
  end

  test "two bills on one category share what is saved by due date" do
    save_up_bill(amount: "300", due: Date.new(2027, 2, 15), name: "Road tax")
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))

    december = budget_for(Date.new(2026, 12, 1))

    assert_equal 220, line_for(december).save_up_amount, "100 for the 3 months to February plus 120 for the 10 to September"
  end

  test "copying last month carries the share along instead of adding it twice" do
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))
    december.update!(budgeted_spending: 5000)
    line_for(december).update_budgeted_spending!(170)

    january = budget_for(Date.new(2027, 1, 1))
    january.copy_from!(december.reload)

    line = line_for(january)
    assert_equal 170, line.rolled_over_amount
    assert_equal BigDecimal("114.45"), line.save_up_amount, "1,030 still missing over 9 months"
    assert_equal BigDecimal("164.45"), line.budgeted_spending, "the copied 50 on top stay, the share is replaced, not added"
  end

  test "a bill in a subcategory funds the subcategory and its parent with it" do
    child = Category.create!(name: "Car", parent: @category, family: @family, color: "#aaaaaa")
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15), category: child)

    december = budget_for(Date.new(2026, 12, 1))

    assert_equal 120, december.budget_categories.find_by(category: child).budgeted_spending
    assert_equal 120, line_for(december).budgeted_spending
  end

  test "applying twice changes nothing the second time" do
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))

    assert_not Budget::SaveUpAllocator.new(december, user: @user).apply!
  end

  test "a refresh counts spending since the carry was last stored" do
    save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    december = budget_for(Date.new(2026, 12, 1))
    december.update!(budgeted_spending: 5000)
    budget_for(Date.new(2027, 1, 1)).update!(budgeted_spending: 5000)
    january = budget_for(Date.new(2027, 1, 1))
    assert_equal 120, line_for(january).save_up_amount

    create_transaction(account: accounts(:depository), amount: 60, date: Date.new(2026, 12, 5), category: @category)
    Budget::SaveUpAllocator.refresh_for!(@family, user: @user)

    line = line_for(january)
    assert_equal 60, line.rolled_over_amount
    assert_equal BigDecimal("126.67"), line.save_up_amount, "1,140 still missing over 9 months"
  end

  test "a bill on an account left out of reports stays out of its owner's personal month" do
    accounts(:depository).update!(exclude_from_reports: true)
    series = save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    personal = @family.budgets.create!(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 31), currency: "USD", user: @user)
    personal.sync_budget_categories

    assert_not Budget::SaveUpAllocator.new(personal, user: @user).apply!
    assert_equal 0, line_for(personal).save_up_amount
    assert_nil Budget::SaveUpAllocator.new(personal, user: @user).share_for_series(series)
  end

  test "a bill whose category kept its share for a missing rate shows no new share" do
    usd = save_up_bill(amount: "1200", due: Date.new(2027, 9, 15))
    eur = save_up_bill(amount: "300", due: Date.new(2027, 2, 15), name: "Road tax")
    december = budget_for(Date.new(2026, 12, 1))
    assert_equal 220, line_for(december).save_up_amount

    eur.update_columns(currency: "EUR")
    usd.update!(amount: 2400)
    ExchangeRate.stubs(:find_or_fetch_rate).returns(nil)
    Budget::SaveUpAllocator.refresh_for!(@family, user: @user)

    allocator = Budget::SaveUpAllocator.new(december.reload, user: @user)
    assert_equal 220, line_for(december).save_up_amount, "the line keeps what it had"
    assert_nil allocator.share_for_series(usd), "the new 240 never reached the budget"
    assert allocator.share_kept_for?(usd)
  end

  private
    def save_up_bill(amount:, due:, name: "Car insurance", category: @category, account: accounts(:depository))
      series = RecurringTransaction::DeclaredBill.new(
        family: @family,
        user: @user,
        attrs: {
          name: name,
          amount: amount,
          account_id: account.id,
          first_due_on: due.iso8601,
          frequency_preset: "annual",
          category_id: category.id,
          save_up: "1"
        }
      ).build
      assert RecurringTransaction::DeclaredBill.save(series), series.errors.full_messages.to_sentence
      series
    end

    def budget_for(date)
      Budget.find_or_bootstrap(@family, start_date: date, user: @user)
    end

    def line_for(budget, category: @category)
      budget.budget_categories.find_by(category: category)
    end
end
