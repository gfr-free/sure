require "application_system_test_case"

# Turning on "save up until it is due" in the bill dialog puts the monthly
# share into this month's budget line of the bill's category.
class SaveUpBillTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    sign_in @user = users(:family_admin)
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => true))
    @family = @user.family
    @category = Category.create!(name: "Car insurance", family: @family, color: "#aaaaaa")
    @due = Date.current.beginning_of_month.next_month(9) + 14

    @bill = RecurringTransaction::DeclaredBill.new(
      family: @family,
      user: @user,
      attrs: {
        name: "Car insurance", amount: "1200", account_id: accounts(:depository).id,
        first_due_on: @due.iso8601, frequency_preset: "annual", category_id: @category.id
      }
    ).build
    RecurringTransaction::DeclaredBill.save(@bill)
  end

  test "the switch in the bill dialog funds the category's budget line" do
    visit edit_recurring_transaction_url(@bill)

    find("label[for='recurring_transaction_save_up']").click
    assert find("#recurring_transaction_save_up", visible: :all).checked?
    perform_enqueued_jobs(only: SaveUpRefreshJob) do
      click_on I18n.t("recurring_transactions.form.submit")

      assert_text I18n.t("recurring_transactions.update.success")
    end
    assert @bill.reload.save_up?

    budget = Budget.find_existing(@family, start_date: Date.current, user: @user)
    line = budget.budget_categories.find_by(category: @category)
    assert_equal 120, line.save_up_amount
    assert line.rollover_enabled?

    visit budget_budget_categories_url(budget)
    assert_selector "input[name='budget_category[budgeted_spending]'][value='120.0']"
  end
end
