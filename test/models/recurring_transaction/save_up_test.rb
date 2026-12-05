require "test_helper"

class RecurringTransaction::SaveUpTest < ActiveSupport::TestCase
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

    assert_equal Date.new(2027, 9, 15), RecurringTransaction::SaveUp.new(series).due_on
  end

  test "the share spreads what is missing over the months left, the due month included" do
    plan = RecurringTransaction::SaveUp.new(create_bill(frequency: "annual", amount: "1200", due: Date.new(2027, 9, 15)))
    december = budget_for(Date.new(2026, 12, 1))

    assert_equal 10, plan.months_left_from(december.start_date, family: @family)
    assert_equal 120, plan.monthly_share(december, saved: 0)
    assert_equal 80, plan.monthly_share(december, saved: 400)
    assert_equal 0, plan.monthly_share(december, saved: 1500), "saved more than the bill costs asks for nothing"
  end

  test "an uneven split rounds up so the bill is fully funded" do
    plan = RecurringTransaction::SaveUp.new(create_bill(frequency: "annual", amount: "1000", due: Date.new(2027, 2, 15)))

    assert_equal BigDecimal("333.34"), plan.monthly_share(budget_for(Date.new(2026, 12, 1)), saved: 0)
  end

  test "a month after the due month has nothing to fund" do
    plan = RecurringTransaction::SaveUp.new(create_bill(frequency: "once", amount: "500", due: Date.new(2026, 12, 20)))

    assert_equal 0, plan.months_left_from(Date.new(2027, 1, 1), family: @family)
    assert_equal 500, plan.monthly_share(budget_for(Date.new(2026, 12, 1)), saved: 0)
  end

  test "a bill in a currency without a rate into the budget has no share" do
    plan = RecurringTransaction::SaveUp.new(create_bill(frequency: "annual", amount: "1200", currency: "EUR"))
    ExchangeRate.stubs(:find_or_fetch_rate).returns(nil)

    assert_nil plan.monthly_share(budget_for(Date.new(2026, 12, 1)), saved: 0)
    assert_nil plan.status_for(@user)
  end

  test "status reads the share from the budget the user opens now" do
    series = create_bill(frequency: "annual", amount: "1200", due: Date.new(2027, 9, 15))
    series.update!(save_up: true)

    status = RecurringTransaction::SaveUp.new(series).status_for(@user)

    assert_equal Date.new(2027, 9, 15), status.due_on
    assert_equal 10, status.months_left
    assert_equal Money.new(120, "USD"), status.share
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

    def budget_for(date)
      Budget.find_or_bootstrap(@family, start_date: date, user: @user)
    end
end
