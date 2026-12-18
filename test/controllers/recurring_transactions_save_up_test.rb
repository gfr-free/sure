require "test_helper"

# The "save up until it is due" switch on a bill: the dialog, the update and
# create paths, and what the bill's drawer then says.
class RecurringTransactionsSaveUpTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Date.new(2026, 12, 10)
    sign_in @user = users(:family_admin)
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => true))
    @family = @user.family
    @category = Category.create!(name: "Car insurance", family: @family, color: "#aaaaaa")
    ensure_tailwind_build
  end

  teardown { travel_back }

  test "the add and edit dialogs offer the switch" do
    get new_recurring_transaction_url, headers: { "Turbo-Frame" => "modal" }
    assert_select "input[type=checkbox][name='recurring_transaction[save_up]']"

    get edit_recurring_transaction_url(yearly_bill), headers: { "Turbo-Frame" => "modal" }
    assert_select "input[type=checkbox][name='recurring_transaction[save_up]']"
  end

  test "turning it on writes the share into this month's budget" do
    budget = Budget.find_or_bootstrap(@family, start_date: Date.current, user: @user)
    series = yearly_bill

    perform_enqueued_jobs(only: SaveUpRefreshJob) do
      patch recurring_transaction_url(series), params: { recurring_transaction: { save_up: "1" } }
    end

    assert_redirected_to recurring_transactions_url
    assert series.reload.save_up?
    line = budget.budget_categories.find_by(category: @category)
    assert_equal 120, line.save_up_amount
    assert_equal 120, line.budgeted_spending
    assert line.rollover_enabled?
  end

  test "turning it off takes the share back out" do
    budget = Budget.find_or_bootstrap(@family, start_date: Date.current, user: @user)
    series = yearly_bill
    perform_enqueued_jobs(only: SaveUpRefreshJob) do
      patch recurring_transaction_url(series), params: { recurring_transaction: { save_up: "1" } }
      patch recurring_transaction_url(series), params: { recurring_transaction: { save_up: "0" } }
    end

    assert_not series.reload.save_up?
    assert_equal 0, budget.budget_categories.find_by(category: @category).save_up_amount
  end

  test "a monthly bill is refused with the reason in the dialog" do
    series = yearly_bill(frequency: "monthly")

    patch recurring_transaction_url(series), params: { recurring_transaction: { save_up: "1" } }

    assert_response :unprocessable_entity
    assert_not series.reload.save_up?
    assert_includes response.body, I18n.t("activerecord.errors.models.recurring_transaction.attributes.save_up.needs_rare_bill")
  end

  test "a new bill can be saved up for right away" do
    budget = Budget.find_or_bootstrap(@family, start_date: Date.current, user: @user)

    perform_enqueued_jobs(only: SaveUpRefreshJob) do
      post recurring_transactions_url, params: { recurring_transaction: {
        name: "Car insurance", amount: "1200", account_id: accounts(:depository).id,
        first_due_on: "2027-09-15", frequency_preset: "annual", category_id: @category.id, save_up: "1"
      } }
    end

    assert_redirected_to bills_url
    assert @family.recurring_transactions.find_by(name: "Car insurance").save_up?
    assert_equal 120, budget.budget_categories.find_by(category: @category).save_up_amount
  end

  test "income ignores the switch" do
    post recurring_transactions_url, params: { recurring_transaction: {
      name: "Salary", amount: "3000", account_id: accounts(:depository).id, is_income: "1",
      first_due_on: "2027-01-15", frequency_preset: "annual", save_up: "1"
    } }

    assert_not @family.recurring_transactions.find_by(name: "Salary").save_up?
  end

  test "a member with read-only access cannot turn it on" do
    series = yearly_bill(account: accounts(:credit_card))
    member = users(:family_member)
    member.update!(preferences: (member.preferences || {}).merge("preview_features_enabled" => true))
    sign_in member

    patch recurring_transaction_url(series), params: { recurring_transaction: { save_up: "1" } }

    assert_response :not_found
    assert_not series.reload.save_up?
  end

  test "the bill's drawer says what this month puts aside" do
    Budget.find_or_bootstrap(@family, start_date: Date.current, user: @user)
    series = yearly_bill
    series.update!(save_up: true)

    get bill_url(series, display: "drawer"), headers: { "Turbo-Frame" => "drawer" }

    assert_response :success
    assert_includes response.body, I18n.t("bills.save_up.title")
    assert_includes response.body, I18n.t("bills.save_up.share", amount: "$120.00", count: 10)
  end

  test "the drawer says the month kept its share when a bill in the category has no rate" do
    Budget.find_or_bootstrap(@family, start_date: Date.current, user: @user)
    series = yearly_bill
    series.update!(save_up: true)
    other = yearly_bill
    other.update!(save_up: true)
    other.update_columns(currency: "EUR")
    ExchangeRate.stubs(:find_or_fetch_rate).returns(nil)

    get bill_url(series, display: "drawer"), headers: { "Turbo-Frame" => "drawer" }

    assert_response :success
    assert_includes response.body, I18n.t("bills.save_up.share_kept")
    assert_not_includes response.body, I18n.t("bills.save_up.not_in_budget")
  end

  test "a bill that is not saved up for shows no such note" do
    get bill_url(yearly_bill, display: "drawer"), headers: { "Turbo-Frame" => "drawer" }

    assert_response :success
    assert_not_includes response.body, I18n.t("bills.save_up.title")
  end

  test "a frequency edit alone refreshes the budgets" do
    budget = Budget.find_or_bootstrap(@family, start_date: Date.current, user: @user)
    series = yearly_bill
    series.update!(save_up: true)

    assert_enqueued_with(job: SaveUpRefreshJob, args: [ @family ]) do
      patch recurring_transaction_url(series), params: { recurring_transaction: { frequency_preset: "semiannual" } }
    end
    perform_enqueued_jobs(only: SaveUpRefreshJob)

    assert_equal "semiannual", RecurringTransaction::FrequencyPreset.detect(series.reload).key
    assert_not_equal 120, budget.budget_categories.find_by(category: @category).save_up_amount
  end

  test "a bill that is not saved up for queues no refresh" do
    series = yearly_bill

    assert_no_enqueued_jobs(only: SaveUpRefreshJob) do
      patch recurring_transaction_url(series), params: { recurring_transaction: { notes: "Paid by card" } }
    end
  end

  private
    def yearly_bill(frequency: "annual", account: accounts(:depository))
      series = RecurringTransaction::DeclaredBill.new(
        family: @family,
        user: users(:family_admin),
        attrs: {
          name: "Car insurance #{SecureRandom.hex(3)}",
          amount: "1200",
          account_id: account.id,
          first_due_on: "2027-09-15",
          frequency_preset: frequency,
          category_id: @category.id
        }
      ).build
      assert RecurringTransaction::DeclaredBill.save(series), series.errors.full_messages.to_sentence
      series
    end
end
