require "test_helper"

# One fetch can return a new movement twice: once with an identifier and once
# without. The ASPSP's row order is not guaranteed, so the result must not
# depend on which copy comes first.
class EnableBankingItem::ImporterIdentifiedFirstTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @account = accounts(:depository)

    @enable_banking_item = EnableBankingItem.create!(
      family: @family,
      name: "Test EB",
      country_code: "ES",
      application_id: "test_app_id",
      client_certificate: "test_cert",
      session_id: "test_session",
      session_expires_at: 1.day.from_now,
      sync_start_date: 1.month.ago.to_date
    )
    @enable_banking_account = EnableBankingAccount.create!(
      enable_banking_item: @enable_banking_item,
      name: "Current Account",
      uid: "hash_identified_first",
      account_id: "uuid-identified-first",
      currency: "EUR"
    )
    AccountProvider.create!(account: @account, provider: @enable_banking_account)

    @importer = EnableBankingItem::Importer.new(@enable_banking_item, enable_banking_provider: mock())
    @importer.stubs(:include_pending?).returns(false)
    @importer.stubs(:determine_sync_start_date).returns(1.month.ago.to_date)
  end

  def booked_tx(transaction_id: nil, entry_reference: nil)
    {
      transaction_id: transaction_id,
      entry_reference: entry_reference,
      booking_date: Date.current.to_s,
      transaction_amount: { amount: "60.28", currency: "EUR" },
      credit_debit_indicator: "DBIT",
      creditor: { name: "Grocery Store" },
      remittance_information: [ "Card purchase" ],
      status: "BOOK"
    }.compact
  end

  def sync(rows)
    @importer.stubs(:fetch_paginated_transactions).with(@enable_banking_account, has_entry(transaction_status: "BOOK")).returns([ rows, false ])
    @importer.stubs(:fetch_paginated_transactions).with(@enable_banking_account, has_entry(transaction_status: "PDNG")).returns([ [], false ])
    @importer.send(:fetch_and_store_transactions, @enable_banking_account)
    EnableBankingAccount::Transactions::Processor.new(@enable_banking_account.reload).process
  end

  def entries
    @account.entries.where(source: "enable_banking")
  end

  test "imports once when the copy with a transaction_id comes before the identifierless copy" do
    identified = booked_tx(transaction_id: "txn-1")

    sync([ identified, booked_tx ])

    assert_equal [ EnableBankingEntry::Processor.compute_external_id(identified) ], entries.pluck(:external_id)
  end

  test "imports once when the copy with transaction_id and entry_reference comes first" do
    identified = booked_tx(transaction_id: "txn-2", entry_reference: "REF-2")

    sync([ identified, booked_tx ])

    assert_equal [ EnableBankingEntry::Processor.compute_external_id(identified) ], entries.pluck(:external_id)
  end

  test "imports once when the identifierless copy comes first" do
    identified = booked_tx(transaction_id: "txn-3")

    sync([ booked_tx, identified ])

    assert_equal [ EnableBankingEntry::Processor.compute_external_id(identified) ], entries.pluck(:external_id)
  end

  test "later syncs keep a single entry" do
    identified = booked_tx(transaction_id: "txn-4")

    sync([ identified, booked_tx ])
    sync([ identified, booked_tx ])
    sync([ identified ])

    assert_equal 1, entries.count
  end

  test "a second identical purchase that gets its own id later stays separate" do
    sync([ booked_tx(transaction_id: "txn-5"), booked_tx ])
    sync([ booked_tx(transaction_id: "txn-5"), booked_tx(transaction_id: "txn-6") ])

    assert_equal 2, entries.count
  end
end
