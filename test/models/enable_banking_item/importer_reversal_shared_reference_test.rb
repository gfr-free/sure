require "test_helper"

# Some ASPSPs give a charge and its reversal the same entry_reference and no
# transaction_id. Both are real movements: they must become two entries that
# offset each other, whatever order the rows come in, across syncs, and without
# moving an entry that already exists.
class EnableBankingItem::ImporterReversalSharedReferenceTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @account = accounts(:depository)

    @enable_banking_item = EnableBankingItem.create!(
      family: @family,
      name: "Test EB",
      country_code: "DE",
      application_id: "test_app_id",
      client_certificate: "test_cert",
      session_id: "test_session",
      session_expires_at: 1.day.from_now,
      sync_start_date: 30.days.ago.to_date
    )
    @enable_banking_account = EnableBankingAccount.create!(
      enable_banking_item: @enable_banking_item,
      name: "Card account",
      uid: "hash_reversal_ref",
      account_id: "uuid-reversal-ref",
      currency: "EUR"
    )
    AccountProvider.create!(account: @account, provider: @enable_banking_account)

    @importer = EnableBankingItem::Importer.new(@enable_banking_item, enable_banking_provider: mock())
    @importer.stubs(:include_pending?).returns(false)
  end

  test "a charge and its reversal in one fetch import as two offsetting entries" do
    sync(booked: [ row("CRDT"), row("DBIT") ])

    assert_equal({ "enable_banking_R1" => BigDecimal("12.34"), "enable_banking_R1_crdt" => BigDecimal("-12.34") }, amounts_by_id)
    assert_equal 2, stored_rows.size
  end

  test "the ids do not depend on the order of the rows" do
    sync(booked: [ row("DBIT"), row("CRDT") ])
    before = entries_snapshot

    sync(booked: [ row("CRDT"), row("DBIT") ])

    assert_equal before, entries_snapshot
  end

  test "a reversal arriving in a later sync keeps the charge and adds its own entry" do
    sync(booked: [ row("DBIT") ])
    charge = entry!("enable_banking_R1")
    charge.update!(notes: "parking")

    sync(booked: [ row("CRDT") ])

    assert_equal %w[CRDT DBIT], stored_rows.map { |tx| tx["credit_debit_indicator"] }.sort
    assert_equal({ "enable_banking_R1" => BigDecimal("12.34"), "enable_banking_R1_crdt" => BigDecimal("-12.34") }, amounts_by_id)
    assert_equal [ charge.id, "parking" ], [ entry!("enable_banking_R1").id, entry!("enable_banking_R1").notes ]
  end

  test "an entry left holding the reversal keeps it and the charge is added" do
    @enable_banking_account.update!(raw_transactions_payload: [ row("DBIT"), row("CRDT") ])
    reversal = @account.entries.create!(
      name: "Refund", date: 3.days.ago.to_date, amount: BigDecimal("-12.34"), currency: "EUR",
      source: "enable_banking", external_id: "enable_banking_R1", entryable: Transaction.new(category: categories(:income))
    )

    EnableBankingAccount::Transactions::Processor.new(@enable_banking_account.reload).process

    assert_equal({ "enable_banking_R1" => BigDecimal("-12.34"), "enable_banking_R1_dbit" => BigDecimal("12.34") }, amounts_by_id)
    assert_equal [ reversal.id, categories(:income).id ], [ entry!("enable_banking_R1").id, entry!("enable_banking_R1").transaction.category_id ]
  end

  test "a corrected row of the same direction still replaces its entry" do
    sync(booked: [ row("DBIT") ])
    sync(booked: [ row("DBIT", amount: "12.50") ])

    assert_equal({ "enable_banking_R1" => BigDecimal("12.50") }, amounts_by_id)
    assert_equal 1, stored_rows.size
  end

  test "a pending card hold settles into the charge, not into the reversal listed first" do
    @importer.stubs(:include_pending?).returns(true)
    sync(booked: [], pending: [ row("DBIT", status: "PDNG") ])
    hold = entry!("enable_banking_R1")
    assert hold.transaction.pending?

    sync(booked: [ row("CRDT"), row("DBIT") ], pending: [])

    assert_equal({ "enable_banking_R1" => BigDecimal("12.34"), "enable_banking_R1_crdt" => BigDecimal("-12.34") }, amounts_by_id)
    assert_equal hold.id, entry!("enable_banking_R1").id
    assert_not hold.reload.transaction.pending?
    assert_not entry!("enable_banking_R1_crdt").transaction.pending?
  end

  test "a reversal with its own transaction_id does not settle the charge's pending hold" do
    @importer.stubs(:include_pending?).returns(true)
    sync(booked: [], pending: [ row("DBIT", status: "PDNG") ])
    hold = entry!("enable_banking_R1")
    hold.update!(notes: "parking")

    sync(booked: [ row("CRDT", transaction_id: "tid-2"), row("DBIT", transaction_id: "tid-1") ], pending: [])

    charge = @account.entries.where(source: "enable_banking").find_by!(amount: BigDecimal("12.34"))
    assert_equal [ hold.id, "parking" ], [ charge.id, charge.notes ]
    assert_not charge.transaction.pending?
    assert_equal({ "enable_banking_tid-1" => BigDecimal("12.34"), "enable_banking_tid-2" => BigDecimal("-12.34") }, amounts_by_id)
  end

  test "a row without credit_debit_indicator counts as the debit" do
    sync(booked: [ row("CRDT"), row(nil) ])

    assert_equal({ "enable_banking_R1" => BigDecimal("12.34"), "enable_banking_R1_crdt" => BigDecimal("-12.34") }, amounts_by_id)
  end

  test "rows sharing a transaction_id and the entry_reference are split by direction too" do
    sync(booked: [ row("DBIT", transaction_id: "tid-1"), row("CRDT", transaction_id: "tid-1") ])

    assert_equal({ "enable_banking_tid-1" => BigDecimal("12.34"), "enable_banking_tid-1_crdt" => BigDecimal("-12.34") }, amounts_by_id)
  end

  private

    def row(direction, amount: "12.34", status: "BOOK", transaction_id: nil)
      {
        transaction_id: transaction_id,
        entry_reference: "R1",
        booking_date: 3.days.ago.to_date.to_s,
        value_date: 3.days.ago.to_date.to_s,
        transaction_amount: { amount: amount, currency: "EUR" },
        creditor: { name: "Example Store" },
        credit_debit_indicator: direction,
        status: status
      }
    end

    def sync(booked:, pending: nil)
      @importer.stubs(:fetch_paginated_transactions)
               .with(@enable_banking_account, has_entries(transaction_status: "BOOK")).returns([ booked, false ])
      unless pending.nil?
        @importer.stubs(:fetch_paginated_transactions)
                 .with(@enable_banking_account, has_entries(transaction_status: "PDNG")).returns([ pending, false ])
      end

      assert @importer.send(:fetch_and_store_transactions, @enable_banking_account)[:success]
      EnableBankingAccount::Transactions::Processor.new(@enable_banking_account.reload).process
    end

    def stored_rows
      @enable_banking_account.reload.raw_transactions_payload.map(&:with_indifferent_access)
    end

    def entry!(external_id)
      @account.entries.find_by!(source: "enable_banking", external_id: external_id)
    end

    def amounts_by_id
      @account.entries.where(source: "enable_banking").pluck(:external_id, :amount).to_h
    end

    def entries_snapshot
      @account.entries.where(source: "enable_banking").pluck(:id, :external_id, :amount).sort
    end
end
