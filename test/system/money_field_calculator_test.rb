require "application_system_test_case"

class MoneyFieldCalculatorTest < ApplicationSystemTestCase
  setup do
    sign_in users(:family_admin)
    visit new_transaction_path
    # The open/closed choice lives in localStorage and survives between tests.
    execute_script("window.localStorage.clear()")
    visit new_transaction_path
  end

  test "operator row stays closed until the calculator button opens it" do
    amount = find("[data-money-field-target='amount']")
    amount.click

    assert_selector "[data-money-field-target='operators']:not([data-expanded])", visible: :all
    assert_no_selector "button[aria-label='Add']"

    find("button[aria-label='Show calculator']").click

    assert_selector "[data-money-field-target='operators'][data-expanded]"
    assert_selector "button[aria-label='Add']"
    assert_selector "[data-money-field-target='amount']:focus"
    assert_selector "[data-money-field-target='amount'][placeholder='e.g. 12.50+4.30']"
  end

  test "shows the result of an expression only while one is typed" do
    amount = find("[data-money-field-target='amount']")
    preview = "[data-money-field-target='preview']"

    amount.fill_in with: "16.80"
    assert_selector preview, text: "", exact_text: true, visible: :all

    amount.fill_in with: "12.50+4.30"
    assert_selector preview, exact_text: "= 16.80"

    amount.fill_in with: "12.50+"
    assert_selector preview, text: "", exact_text: true, visible: :all
  end

  test "operator buttons build an expression and = evaluates it in place" do
    amount = find("[data-money-field-target='amount']")
    amount.click
    find("button[aria-label='Show calculator']").click

    amount.send_keys "12.50"
    find("button[aria-label='Add']").click
    amount.send_keys "4.30"
    assert_selector "[data-money-field-target='preview']", exact_text: "= 16.80"

    find("button[aria-label='Calculate']").click

    assert_selector("[data-money-field-target='amount']") { |input| input.value == "16.80" }
    assert_selector "[data-money-field-target='amount']:focus"
    assert_selector "[data-money-field-target='preview']", text: "", exact_text: true, visible: :all
  end

  test "remembers an open calculator for the next amount field" do
    find("[data-money-field-target='amount']").click
    find("button[aria-label='Show calculator']").click
    assert_selector "button[aria-label='Add']"

    visit new_transaction_path
    find("[data-money-field-target='amount']").click

    assert_selector "button[aria-label='Add']"
    find("button[aria-label='Hide calculator']").click
    assert_no_selector "button[aria-label='Add']"

    visit new_transaction_path
    find("[data-money-field-target='amount']").click
    assert_no_selector "button[aria-label='Add']"
  end

  test "the row closes when focus leaves the field and opens again on return" do
    amount = find("[data-money-field-target='amount']")
    amount.click
    find("button[aria-label='Show calculator']").click
    assert_selector "button[aria-label='Add']"

    fill_in "Date", with: Date.current
    assert_no_selector "button[aria-label='Add']"

    amount.click
    assert_selector "button[aria-label='Add']"
  end

  test "the button opens the row even when the saved choice is open and the field is unfocused" do
    execute_script("window.localStorage.setItem('moneyField.calculatorOpen', 'true')")
    visit new_transaction_path
    assert_selector "button[aria-label='Show calculator']"

    find("button[aria-label='Show calculator']").click

    assert_selector "button[aria-label='Add']"
    assert_selector "[data-money-field-target='amount']:focus"
    assert_equal "true", evaluate_script("window.localStorage.getItem('moneyField.calculatorOpen')")
  end

  test "an opened calculator carries over to the other money fields on the page" do
    @user = users(:family_admin)
    @user.update!(show_sidebar: false, show_ai_sidebar: false)
    Security.stubs(:provider).returns(nil)
    Security.stubs(:providers).returns([])
    visit account_path(accounts(:investment), tab: "holdings")
    click_on "New activity"

    price = find_field("model[price]")
    price.click
    within(price.ancestor("[data-controller='money-field']")) do
      find("button[aria-label='Show calculator']").click
      assert_selector "button[aria-label='Add']"
    end

    fee = find_field("model[fee]")
    fee.click
    within(fee.ancestor("[data-controller='money-field']")) do
      assert_selector "button[aria-label='Add']"
      assert_selector "button[aria-label='Hide calculator']"
    end
  end
end
