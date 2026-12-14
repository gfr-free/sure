require "test_helper"

class InvestmentsControllerTest < ActionDispatch::IntegrationTest
  include AccountableResourceInterfaceTest

  setup do
    sign_in @user = users(:family_admin)
    @account = accounts(:investment)
  end

  test "the investment type select is labelled from the locale" do
    get new_investment_url
    assert_response :success
    assert_select "label[for=account_accountable_attributes_subtype]", text: "Investment type"
  end

  test "update persists transfers_count_as_contribution and reconciles incoming transfers" do
    assert @account.transfers_count_as_contribution?
    transfer = Transfer::Creator.new(
      family: @account.family, source_account_id: accounts(:depository).id,
      destination_account_id: @account.id, date: Date.current, amount: 100
    ).create
    assert_equal "investment_contribution", transfer.outflow_transaction.kind

    patch investment_path(@account), params: { account: { transfers_count_as_contribution: "0" } }

    assert_redirected_to account_path(@account)
    assert_not @account.reload.transfers_count_as_contribution?
    assert_equal "funds_movement", transfer.outflow_transaction.reload.kind
    assert_nil transfer.outflow_transaction.category_id

    patch investment_path(@account), params: { account: { transfers_count_as_contribution: "1" } }

    assert @account.reload.transfers_count_as_contribution?
    assert_equal "investment_contribution", transfer.outflow_transaction.reload.kind
    assert_equal @account.family.investment_contributions_category, transfer.outflow_transaction.category
  end

  test "edit form renders the contribution toggle only for accounts it applies to" do
    get edit_investment_url(@account)
    assert_response :success
    assert_select "input[type=checkbox][name='account[transfers_count_as_contribution]']", 1

    get edit_account_url(accounts(:crypto))
    assert_response :success
    assert_select "input[type=checkbox][name='account[transfers_count_as_contribution]']", 1

    get edit_account_url(accounts(:depository))
    assert_response :success
    assert_select "input[name='account[transfers_count_as_contribution]']", 0
  end

  test "changing the method starts one sync of the account" do
    assert @account.cost_basis_average?
    Account.any_instance.expects(:sync_later).once

    patch investment_path(@account), params: { account: { cost_basis_method: "fifo" } }

    assert_redirected_to account_path(@account)
    assert @account.reload.cost_basis_fifo?
  end

  test "resubmitting the same method starts no sync" do
    Account.any_instance.expects(:sync_later).never

    patch investment_path(@account), params: { account: { name: "Renamed", cost_basis_method: "average" } }

    assert_redirected_to account_path(@account)
    assert_equal "Renamed", @account.reload.name
  end

  test "an unknown method is rejected" do
    Account.any_instance.expects(:sync_later).never

    patch investment_path(@account), params: { account: { cost_basis_method: "lifo" } }

    assert_response :unprocessable_entity
    assert @account.reload.cost_basis_average?
  end

  test "the method select is on the form of an account that supports trades, and only there" do
    get edit_investment_path(@account)
    assert_select "select[name='account[cost_basis_method]'] option", count: 2

    get edit_depository_path(accounts(:depository))
    assert_response :success
    assert_select "select[name='account[cost_basis_method]']", count: 0
  end

  test "a new account starts on average whatever the form submits" do
    assert_difference "Account.count", 1 do
      post investments_path, params: {
        account: { name: "New brokerage", currency: "USD", balance: 1000, accountable_type: "Investment", cost_basis_method: "fifo" }
      }
    end

    assert Account.order(:created_at).last.cost_basis_average?
  end

  test "an account that does not support trades ignores a submitted method" do
    depository = accounts(:depository)
    Account.any_instance.expects(:sync_later).never

    patch depository_path(depository), params: { account: { cost_basis_method: "fifo" } }

    assert depository.reload.cost_basis_average?
  end

  # A linked account's provider sync overwrites any attribute not locked, so
  # a field edited on the form is locked whether or not the method changes.
  test "renaming a linked account locks its name, the method unchanged" do
    AccountProvider.create!(account: @account, provider: plaid_accounts(:one))
    assert_not @account.locked?(:name)

    patch investment_path(@account), params: { account: { name: "Renamed", cost_basis_method: "average" } }

    assert_redirected_to account_path(@account)
    assert @account.reload.locked?(:name)
  end

  test "renaming a linked account locks its name, the method changed" do
    AccountProvider.create!(account: @account, provider: plaid_accounts(:one))
    assert_not @account.locked?(:name)

    patch investment_path(@account), params: { account: { name: "Renamed", cost_basis_method: "fifo" } }

    assert_redirected_to account_path(@account)
    @account.reload
    assert @account.locked?(:name)
    assert @account.cost_basis_fifo?
  end
end
