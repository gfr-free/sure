require "test_helper"

class EnableBankingEntry::PendingPayeeTest < ActiveSupport::TestCase
  setup do
    @account = accounts(:depository)
    item = EnableBankingItem.create!(family: families(:dylan_family), name: "Test Enable Banking", country_code: "DE",
                                     application_id: "test_app_id", client_certificate: "test_cert")
    @eb_account = EnableBankingAccount.create!(enable_banking_item: item, name: "Checking", uid: "eb_uid_payee", currency: "EUR")
    AccountProvider.create!(account: @account, provider: @eb_account)
  end

  test "a booking without merchant category code keeps the merchant of a pending that had one" do
    pending = process(pending_row(mcc: "5732"))
    booked = process(booked_row)

    assert_equal pending.id, booked.id
    booked.reload
    assert_equal "Example Shop", booked.name
    assert_equal "Example Shop", booked.transaction.merchant.name
    assert_equal "Example Settlement Bank", booked.transaction.extra[Account::ProviderImportAdapter::POSTED_NAME_KEY]
    assert_not booked.transaction.pending?
  end

  test "the kept payee survives later syncs, which refresh the posted name" do
    process(pending_row(mcc: "5732"))
    booked = process(booked_row)
    process(booked_row(creditor: "Example Settlement Bank AG"))

    booked.reload
    assert_equal "Example Shop", booked.name
    assert_equal "Example Shop", booked.transaction.merchant.name
    assert_equal "Example Settlement Bank AG", booked.transaction.extra[Account::ProviderImportAdapter::POSTED_NAME_KEY]
  end

  test "a booking with its own merchant category code replaces the pending payee as before" do
    process(pending_row(mcc: "5732"))
    booked = process(booked_row(mcc: "5732", creditor: "Example Shop Ltd"))

    assert_equal "Example Shop Ltd", booked.reload.name
    assert_equal "Example Shop Ltd", booked.transaction.merchant.name
    assert_nil booked.transaction.extra[Account::ProviderImportAdapter::KEPT_PENDING_PAYEE_KEY]
  end

  test "without a merchant category code on the pending nothing changes" do
    process(pending_row(mcc: nil))
    booked = process(booked_row)

    assert_equal "Example Settlement Bank", booked.reload.name
    assert_nil booked.transaction.extra[Account::ProviderImportAdapter::POSTED_NAME_KEY]
  end

  test "a name the user gave the pending stays" do
    pending = process(pending_row(mcc: "5732"))
    pending.update!(name: "Headphones")
    pending.lock_attr!(:name)

    booked = process(booked_row)

    assert_equal "Headphones", booked.reload.name
    assert_equal "Example Shop", booked.transaction.merchant.name
  end

  test "a placeholder or malformed merchant category code does not count as one" do
    [ [ "0000", nil ], [ "  ", nil ], [ "5732", "0000" ], [ "5732", "N/A" ] ].each_with_index do |(pending_mcc, booked_mcc), i|
      process(pending_row(mcc: pending_mcc).merge(entry_reference: "P-#{i}", transaction_amount: { amount: "#{i + 1}.00", currency: "EUR" }))
      booked = process(booked_row(mcc: booked_mcc).merge(entry_reference: "B-#{i}", transaction_amount: { amount: "#{i + 1}.00", currency: "EUR" }))
      expected = pending_mcc == "5732" ? "Example Shop" : "Example Settlement Bank"
      assert_equal expected, booked.reload.name, "pending #{pending_mcc.inspect}, booked #{booked_mcc.inspect}"
    end
  end

  private

    def process(row)
      EnableBankingEntry::Processor.new(row, enable_banking_account: @eb_account).process
    end

    def pending_row(mcc:)
      { transaction_id: nil, entry_reference: "P-1", status: "PDNG", _pending: true,
        booking_date: (Date.current - 3).iso8601, transaction_amount: { amount: "14.20", currency: "EUR" },
        credit_debit_indicator: "DBIT", creditor: { name: "Example Shop" }, merchant_category_code: mcc }
    end

    def booked_row(mcc: nil, creditor: "Example Settlement Bank")
      { transaction_id: nil, entry_reference: "B-1", status: "BOOK", booking_date: Date.current.iso8601,
        transaction_amount: { amount: "14.20", currency: "EUR" }, credit_debit_indicator: "DBIT",
        creditor: { name: creditor }, merchant_category_code: mcc }
    end
end
