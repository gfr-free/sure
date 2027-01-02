require "test_helper"

class RecurringTransaction::SaveUpTest < ActiveSupport::TestCase
  DECEMBER = Date.new(2026, 12, 1)

  setup do
    travel_to Date.new(2026, 12, 10)
    @user = users(:family_admin)
    @family = @user.family
    @category = categories(:one)
  end

  teardown { travel_back }

  test "a yearly or one-off expense bill with a category qualifies" do
    assert save_up_for(frequency: "annual").eligible?
    assert save_up_for(frequency: "once").eligible?
    assert save_up_for(frequency: "quarterly").eligible?
    assert save_up_for(frequency: "interval", frequency_interval: "2", frequency_interval_unit: "monthly").eligible?
    assert save_up_for(frequency: "interval", frequency_interval: "2", frequency_interval_unit: "yearly").eligible?
    assert_not save_up_for(frequency: "interval", frequency_interval: "3", frequency_interval_unit: "weekly").eligible?
  end

  test "a cadence changed in the same edit is the one that counts" do
    series = create_bill(frequency: "annual")
    RecurringTransaction::FrequencyPreset.apply(series, preset: "monthly", day_of_month: 15)

    assert_not RecurringTransaction::SaveUp.new(series).eligible?, "the yearly rule about to be removed no longer counts"
  end

  test "a monthly bill, a bill without category, income and a paused bill do not qualify" do
    assert_not save_up_for(frequency: "monthly").eligible?
    assert_not save_up_for(frequency: "annual", category_id: nil).eligible?
    assert_not save_up_for(frequency: "annual", is_income: "1").eligible?

    paused = create_bill(frequency: "annual")
    paused.update!(status: "paused")
    assert_not RecurringTransaction::SaveUp.new(paused).eligible?
  end

  test "the next due date is found far beyond the 90 days of stored occurrences" do
    series = create_bill(frequency: "annual", due: Date.new(2027, 9, 15))
    # Only occurrences inside the 90-day horizon are stored once a cycle is
    # settled; the next one is then read from the schedule.
    series.recurring_occurrences.delete_all

    assert_equal Date.new(2027, 9, 15), RecurringTransaction::SaveUp.new(series).due_on_for(DECEMBER)
  end

  test "a payment made in its due month stays that month's target" do
    series = create_bill(frequency: "annual", amount: "1200", due: Date.new(2026, 12, 5))
    series.recurring_occurrences.find_by(due_on: Date.new(2026, 12, 5)).update!(status: "paid", closed_at: Time.current, closed_source: "user")
    plan = RecurringTransaction::SaveUp.new(series.reload)

    assert_equal Date.new(2026, 12, 5), plan.due_on_for(DECEMBER)
    assert_equal 1, plan.months_left_from(DECEMBER, family: @family)
    assert_equal 1200, share(plan, saved: 0), "the month's budget is where that payment's spending lands"
    assert_equal Date.new(2027, 12, 5), RecurringTransaction::SaveUp.new(series).due_on_for(Date.new(2027, 1, 1))
  end

  test "an overdue payment is funded in the current month" do
    series = create_bill(frequency: "annual", amount: "600", due: Date.new(2026, 11, 20))
    plan = RecurringTransaction::SaveUp.new(series)

    assert plan.overdue_for?(DECEMBER)
    assert_equal Date.new(2026, 11, 20), plan.due_on_for(DECEMBER)
    assert_equal 600, share(plan, saved: 0)
  end

  test "a later payment that is already paid is skipped for the one after it" do
    series = create_bill(frequency: "annual", amount: "1200", due: Date.new(2027, 2, 15))
    series.recurring_occurrences.find_by(due_on: Date.new(2027, 2, 15)).update!(status: "paid", closed_at: Time.current, closed_source: "user")

    assert_equal Date.new(2028, 2, 15), RecurringTransaction::SaveUp.new(series.reload).due_on_for(DECEMBER)
  end

  test "the share spreads what is missing over the months left, the due month included" do
    plan = RecurringTransaction::SaveUp.new(create_bill(frequency: "annual", amount: "1200", due: Date.new(2027, 9, 15)))

    assert_equal 10, plan.months_left_from(DECEMBER, family: @family)
    assert_equal 120, share(plan, saved: 0)
    assert_equal 80, share(plan, saved: 400)
    assert_equal 0, share(plan, saved: 1500), "saved more than the bill costs asks for nothing"
  end

  test "an uneven split rounds up so the bill is fully funded" do
    plan = RecurringTransaction::SaveUp.new(create_bill(frequency: "annual", amount: "1000", due: Date.new(2027, 2, 15)))

    assert_equal BigDecimal("333.34"), share(plan, saved: 0)
  end

  test "a one-off bill has nothing to fund once its month is over" do
    series = create_bill(frequency: "once", amount: "500", due: Date.new(2026, 12, 20))
    series.recurring_occurrences.update_all(status: "paid", closed_at: Time.current, closed_source: "user")
    plan = RecurringTransaction::SaveUp.new(series.reload)

    assert_equal 500, share(plan, saved: 0)
    assert_nil plan.due_on_for(Date.new(2027, 1, 1))
    assert_equal 0, plan.months_left_from(Date.new(2027, 1, 1), family: @family)
  end

  test "a bill in a currency without a rate into the budget has no share" do
    plan = RecurringTransaction::SaveUp.new(create_bill(frequency: "annual", amount: "1200", currency: "EUR"))
    ExchangeRate.stubs(:find_or_fetch_rate).returns(nil)

    assert_nil share(plan, saved: 0)
    assert_nil plan.status_for(@user)
  end

  test "the share is rounded up in the budget currency's unit" do
    plan = RecurringTransaction::SaveUp.new(create_bill(frequency: "annual", amount: "100000", currency: "JPY", due: Date.new(2027, 6, 15)))

    assert_equal 14286, plan.share_for(currency: "JPY", period_start: DECEMBER, family: @family, saved: 0)
  end

  test "status reads the share from the budget the user opens now" do
    series = create_bill(frequency: "annual", amount: "1200", due: Date.new(2027, 9, 15))
    series.update!(save_up: true)

    december = budget_for(Date.new(2026, 12, 1))
    status = RecurringTransaction::SaveUp.new(series).status_for(@user)

    assert_equal december.budget_categories.find_by(category: @category).save_up_amount, status.share.amount
    assert_equal Date.new(2027, 9, 15), status.due_on
    assert_not status.overdue
    assert_equal 10, status.months_left
    assert_equal Money.new(120, "USD"), status.share
  end

  test "status for a month not opened yet counts the carry it will get" do
    category = Category.create!(name: "Vehicle tax", family: @family, color: "#aaaaaa")
    november = budget_for(Date.new(2026, 11, 1))
    november.update!(budgeted_spending: 5000)
    november.budget_categories.find_by(category: category).tap do |line|
      line.update_budgeted_spending!(600)
      line.choose_rollover!(true)
    end
    Budget::RolloverCalculator.new(family: @family, user: nil).recompute!

    series = create_bill(frequency: "annual", amount: "1200", due: Date.new(2027, 9, 15), category_id: category.id)
    series.update!(save_up: true)
    Budget.find_existing(@family, start_date: Date.current, user: @user)&.destroy!

    before = RecurringTransaction::SaveUp.new(series).status_for(@user)
    assert_nil Budget.find_existing(@family, start_date: Date.current, user: @user), "reading the status creates no budget"
    assert_equal Money.new(60, "USD"), before.share, "600 carried, 600 missing over 10 months"

    budget_for(Date.new(2026, 12, 1))
    after = RecurringTransaction::SaveUp.new(series.reload).status_for(@user)
    assert_equal before.share, after.share, "opening the month does not change the share"
  end

  test "the model refuses the switch on a bill that does not qualify" do
    monthly = create_bill(frequency: "monthly")
    assert_not monthly.update(save_up: true)
    assert monthly.errors.of_kind?(:save_up, :needs_rare_bill)

    uncategorized = create_bill(frequency: "annual", category_id: nil)
    assert_not uncategorized.update(save_up: true)
    assert uncategorized.errors.of_kind?(:save_up, :needs_category)
  end

  test "clearing the category of a save-up bill is refused" do
    series = create_bill(frequency: "annual")
    series.update!(save_up: true)

    assert_not series.update(category_id: nil)
    assert series.errors.of_kind?(:save_up, :needs_category)
  end

  test "a part paid in an earlier month leaves only the rest to fund" do
    series = create_bill(frequency: "annual", amount: "1200", due: Date.new(2026, 11, 20))
    occurrence = series.recurring_occurrences.find_by(due_on: Date.new(2026, 11, 20))
    occurrence.allocations.create!(allocated_amount: 400, currency: "USD", state: "confirmed", source: "user_created", paid_on: Date.new(2026, 11, 25))

    assert_equal 800, share(RecurringTransaction::SaveUp.new(series.reload), saved: 0)
  end

  test "a part paid in the month itself is still that month's spending to fund" do
    series = create_bill(frequency: "annual", amount: "1200", due: Date.new(2026, 11, 20))
    occurrence = series.recurring_occurrences.find_by(due_on: Date.new(2026, 11, 20))
    occurrence.allocations.create!(allocated_amount: 400, currency: "USD", state: "confirmed", source: "user_created", paid_on: Date.new(2026, 12, 2))

    assert_equal 1200, share(RecurringTransaction::SaveUp.new(series.reload), saved: 0)
  end

  test "a snoozed payment does not hide an earlier overdue one" do
    series = create_bill(frequency: "interval", frequency_interval: "2", frequency_interval_unit: "monthly", amount: "300", due: Date.new(2026, 9, 1))
    september, november = [ Date.new(2026, 9, 1), Date.new(2026, 11, 1) ].map do |due|
      series.recurring_occurrences.find_by(due_on: due) ||
        series.recurring_occurrences.create!(family: @family, due_on: due, original_due_on: due, currency: "USD", expected_amount: 300)
    end
    assert november.scheduled?
    september.update!(snoozed_until: Date.new(2027, 2, 1))

    plan = RecurringTransaction::SaveUp.new(series.reload)
    assert_equal Date.new(2026, 11, 1), plan.due_on_for(DECEMBER)
    assert plan.overdue_for?(DECEMBER)
  end

  test "any number of later payments already closed are looked past" do
    series = create_bill(frequency: "annual", amount: "1200", due: Date.new(2027, 2, 15))
    (2027..2030).each do |year|
      due = Date.new(year, 2, 15)
      occurrence = series.recurring_occurrences.find_by(due_on: due) ||
        series.recurring_occurrences.create!(family: @family, due_on: due, original_due_on: due, currency: "USD", expected_amount: 1200)
      occurrence.update!(status: "skipped", closed_at: Time.current, closed_source: "user")
    end

    assert_equal Date.new(2031, 2, 15), RecurringTransaction::SaveUp.new(series.reload).due_on_for(DECEMBER)
  end

  private
    def save_up_for(**attrs)
      RecurringTransaction::SaveUp.new(build_bill(**attrs))
    end

    def create_bill(**attrs)
      series = build_bill(**attrs)
      assert RecurringTransaction::DeclaredBill.save(series), series.errors.full_messages.to_sentence
      series.reload
    end

    def build_bill(frequency:, amount: "1200", due: Date.new(2027, 9, 15), category_id: @category.id, **attrs)
      RecurringTransaction::DeclaredBill.new(
        family: @family,
        user: @user,
        attrs: {
          name: "Car insurance #{SecureRandom.hex(3)}",
          amount: amount,
          account_id: accounts(:depository).id,
          first_due_on: due.iso8601,
          frequency_preset: frequency,
          category_id: category_id
        }.merge(attrs)
      ).build
    end

    def share(plan, saved:)
      plan.share_for(currency: "USD", period_start: DECEMBER, family: @family, saved: saved)
    end

    def budget_for(date)
      Budget.find_or_bootstrap(@family, start_date: date, user: @user)
    end
end
