require "test_helper"

# Edge cases for rows that share a transaction_id without an entry_reference:
# recurring reuse, bank date corrections, mixed date fields, other currencies,
# several accounts, and data stored before ids were told apart by date.
class EnableBankingItem::ImporterSharedTransactionIdEdgeCasesTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @account = accounts(:depository)
    @enable_banking_item, @enable_banking_account = link!(@account, "edge")
    @importer = importer_for(@enable_banking_item)
    @today = Date.current
  end

  test "a monthly payment reusing its transaction_id is imported every month" do
    travel_to(@today - 40.days) { sync(booked: [ row(nil, "50.00", date: @today - 41.days) ]) }

    sync(booked: [ row(nil, "50.00", date: @today - 10.days) ])

    assert_equal [ @today - 41.days, @today - 10.days ], eb_entries.order(:date).pluck(:date)
  end

  test "a row that first comes without booking_date and later with one keeps one entry" do
    sync(booked: [ row(nil, "12.00", date: nil, value_date: @today - 4.days) ])

    sync(booked: [ row(nil, "12.00", date: @today - 4.days, value_date: @today - 4.days) ])

    assert_equal 1, eb_entries.count
  end

  test "a corrected amount on the same date replaces the stored row while a sibling on another date stays" do
    sync(booked: [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days) ])

    sync(booked: [ row(nil, "9.50", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days) ])

    assert_equal [ BigDecimal("7.00"), BigDecimal("9.50") ], eb_entries.order(:amount).pluck(:amount)
  end

  test "two rows on the same date without references still collapse into one" do
    sync(booked: [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 4.days) ])

    assert_equal 1, eb_entries.count
  end

  test "rows with timestamps on the same day count as one date per timestamp string" do
    sync(booked: [ row(nil, "9.00", date: "#{@today - 4.days}T08:00:00Z"), row(nil, "7.00", date: "#{@today - 4.days}T18:00:00Z") ])

    assert_equal 2, eb_entries.count
  end

  test "re-fetching the same rows in any order changes nothing" do
    rows = [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days), row(nil, "5.00", date: @today - 1.day) ]
    sync(booked: rows)
    before = eb_entries.pluck(:id, :external_id, :amount, :date).sort

    sync(booked: rows.reverse)
    sync(booked: rows.rotate)

    assert_equal before, eb_entries.pluck(:id, :external_id, :amount, :date).sort
    assert_equal 3, @enable_banking_account.reload.raw_transactions_payload.size
  end

  test "rows in a foreign currency are told apart by date too" do
    sync(booked: [ row(nil, "9.00", date: @today - 4.days, currency: "JPY"), row(nil, "9.00", date: @today - 2.days, currency: "JPY") ])

    assert_equal [ "JPY", "JPY" ], eb_entries.pluck(:currency)
    assert_equal 2, eb_entries.count
  end

  test "the same transaction_id on another account in another family stays separate" do
    other_account = families(:empty).accounts.create!(
      name: "Other family checking", balance: 0, currency: "EUR", accountable: Depository.new
    )
    other_item, other_eb_account = link!(other_account, "other")
    other_importer = importer_for(other_item)

    sync(booked: [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days) ])
    sync(booked: [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days) ],
         importer: other_importer, eb_account: other_eb_account)

    assert_equal 2, eb_entries.count
    assert_equal 2, other_account.entries.where(source: "enable_banking").count
  end

  test "a pending row settles into its booked row when a sibling on another date is booked too" do
    @importer.stubs(:include_pending?).returns(true)
    sync(booked: [], pending: [ row(nil, "7.00", date: @today - 2.days, status: "PDNG") ])
    pending_entry = eb_entries.sole

    sync(booked: [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days) ], pending: [])

    assert_equal 2, eb_entries.count
    assert_not pending_entry.reload.transaction.pending?
    assert_equal BigDecimal("7.00"), pending_entry.amount
  end

  test "data stored before the update: both rows in the snapshot, one entry, gains the missing entry and keeps the edited one" do
    rows = [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days) ]
    @enable_banking_account.upsert_enable_banking_transactions_snapshot!(rows)
    old_entry = @account.entries.create!(
      name: "Laundromat", date: @today - 2.days, amount: BigDecimal("7.00"), currency: "EUR",
      source: "enable_banking", external_id: "enable_banking_tid-x", entryable: Transaction.new, notes: "kept"
    )

    sync(booked: rows)

    assert_equal 2, eb_entries.count
    assert_equal [ "kept", BigDecimal("7.00") ], [ old_entry.reload.notes, old_entry.amount ]
  end

  test "data stored before the update: the dropped row comes back if the bank still sends it" do
    sync(booked: [ row(nil, "9.00", date: @today - 4.days) ])
    entry = eb_entries.sole
    entry.update!(notes: "kept")

    sync(booked: [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days) ])

    assert_equal 2, eb_entries.count
    assert_equal "kept", entry.reload.notes
    assert_equal "enable_banking_tid-x", entry.external_id
  end

  test "a user-edited amount keeps its entry when a sibling on another date arrives" do
    sync(booked: [ row(nil, "9.00", date: @today - 4.days) ])
    entry = eb_entries.sole
    entry.update!(amount: BigDecimal("8.00"))
    entry.lock_attr!(:amount)

    sync(booked: [ row(nil, "9.00", date: @today - 4.days), row(nil, "9.00", date: @today - 2.days) ])

    assert_equal 2, eb_entries.count
    assert_equal BigDecimal("8.00"), entry.reload.amount
    assert_equal @today - 4.days, entry.date
  end

  test "rows told apart by date keep their entries when the bank re-issues their transaction_id" do
    sync(booked: [ row(nil, "9.00", date: @today - 4.days), row(nil, "7.00", date: @today - 2.days) ])
    before = eb_entries.order(:amount).pluck(:id, :amount)

    sync(booked: [ row(nil, "9.00", date: @today - 4.days, transaction_id: "tid-y"), row(nil, "7.00", date: @today - 2.days, transaction_id: "tid-y") ])

    assert_equal before, eb_entries.order(:amount).pluck(:id, :amount)
  end

  test "an entry under the blank-reference suffix is not handed to a same-amount row on another date" do
    blank_entry = stored_entry!("enable_banking_tid-x_#{Digest::MD5.hexdigest("")}", "10.00", @today - 9.days)

    sync(booked: [ row("r-a", "3.00", date: @today - 5.days), row(nil, "10.00", date: @today - 2.days) ])

    assert_equal [ BigDecimal("10.00"), @today - 9.days ], [ blank_entry.reload.amount, blank_entry.date ]
    assert_equal 3, eb_entries.count
  end

  test "an older plain entry is not rewritten by a reference-less row on its date when a referenced sibling has its own entry" do
    plain = stored_entry!("enable_banking_tid-x", "50.00", @today - 3.days)
    stored_entry!("enable_banking_tid-x_#{Digest::MD5.hexdigest("r-a")}", "50.00", @today - 3.days)

    sync(booked: [ row("r-a", "50.00", date: @today - 3.days), row(nil, "12.00", date: @today - 3.days) ])

    assert_equal BigDecimal("50.00"), plain.reload.amount
  end

  private

    def stored_entry!(external_id, amount, date)
      @account.entries.create!(
        name: "Laundromat", date: date, amount: BigDecimal(amount), currency: "EUR",
        source: "enable_banking", external_id: external_id, entryable: Transaction.new
      )
    end

    def link!(account, suffix)
      item = EnableBankingItem.create!(
        family: account.family, name: "Test EB #{suffix}", country_code: "FR",
        application_id: "test_app_id", client_certificate: "test_cert", session_id: "s-#{suffix}",
        session_expires_at: 1.day.from_now, sync_start_date: Date.current - 120.days
      )
      eb_account = EnableBankingAccount.create!(
        enable_banking_item: item, name: "Account #{suffix}", uid: "uid-#{suffix}",
        account_id: "acc-#{suffix}", currency: account.currency
      )
      AccountProvider.create!(account: account, provider: eb_account)
      [ item, eb_account ]
    end

    def importer_for(item)
      importer = EnableBankingItem::Importer.new(item, enable_banking_provider: mock())
      importer.stubs(:include_pending?).returns(false)
      importer
    end

    def row(entry_reference, amount, date:, status: "BOOK", value_date: nil, currency: "EUR", transaction_id: "tid-x")
      {
        transaction_id: transaction_id,
        entry_reference: entry_reference,
        booking_date: date&.to_s,
        value_date: value_date&.to_s,
        transaction_amount: { amount: amount, currency: currency },
        creditor: { name: "Laundromat" },
        credit_debit_indicator: "DBIT",
        status: status
      }.compact
    end

    def sync(booked:, pending: nil, importer: @importer, eb_account: @enable_banking_account)
      importer.stubs(:fetch_paginated_transactions)
              .with(eb_account, has_entries(transaction_status: "BOOK")).returns([ booked, false ])
      unless pending.nil?
        importer.stubs(:fetch_paginated_transactions)
                .with(eb_account, has_entries(transaction_status: "PDNG")).returns([ pending, false ])
      end

      assert importer.send(:fetch_and_store_transactions, eb_account)[:success]
      EnableBankingAccount::Transactions::Processor.new(eb_account.reload).process
    end

    def eb_entries
      @account.entries.where(source: "enable_banking")
    end
end
