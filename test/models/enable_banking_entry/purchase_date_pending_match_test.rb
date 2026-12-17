require "test_helper"

class EnableBankingEntry::PurchaseDatePendingMatchTest < ActiveSupport::TestCase
  setup do
    @account = accounts(:depository)
    item = EnableBankingItem.create!(family: families(:dylan_family), name: "Test Enable Banking", country_code: "DE",
                                     application_id: "test_app_id", client_certificate: "test_cert")
    @eb_account = EnableBankingAccount.create!(enable_banking_item: item, name: "Checking", uid: "eb_uid_purchase", currency: "EUR")
    AccountProvider.create!(account: @account, provider: @eb_account)
    @posted = Date.current
    @purchase = @posted - 10
  end

  test "a booking that names its purchase day in the remittance claims a pending older than 8 days" do
    pending = process(pending_row(@purchase))
    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T16:20 Card 1234 VISA Debit" ]))

    assert_equal pending.id, booked.id
    assert_equal 1, eb_entries.count
    assert_not booked.reload.transaction.pending?
    assert_equal @purchase, booked.date, "keeps the pending (purchase) date"
  end

  test "transaction_date is used as the purchase day" do
    pending = process(pending_row(@purchase))
    booked = process(booked_row(transaction_date: @purchase.iso8601))

    assert_equal pending.id, booked.id
  end

  test "the purchase day may be off by one day for time zones" do
    pending = process(pending_row(@purchase - 1))
    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T00:20 Card 1234" ]))

    assert_equal pending.id, booked.id
  end

  test "a pending hidden as stale is claimed and shown again" do
    pending = process(pending_row(@purchase))
    Entry.auto_exclude_stale_pending(account: @account, mark: true)
    assert pending.reload.auto_excluded_pending?

    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T16:20 Card 1234" ]))

    assert_equal pending.id, booked.id
    booked.reload
    assert_not booked.excluded?
    assert_not booked.transaction.extra.key?(Entry::AUTO_EXCLUDED_PENDING_KEY)
    assert_not booked.transaction.pending?
  end

  test "a pending the user excluded is never claimed" do
    pending = process(pending_row(@purchase))
    pending.update!(excluded: true)

    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T16:20 Card 1234" ]))

    assert_not_equal pending.id, booked.id
    assert pending.reload.excluded?
  end

  test "an import-locked pending hidden as stale is not claimed" do
    pending = process(pending_row(@purchase))
    Entry.auto_exclude_stale_pending(account: @account, mark: true)
    pending.update_column(:import_locked, true)

    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T16:20 Card 1234" ]))

    assert_not_equal pending.id, booked.id
  end

  test "two pendings on the purchase day claim neither, and the 8-day window does not step in" do
    first = process(pending_row(@purchase, ref: "P-1"))
    second = process(pending_row(@purchase, ref: "P-2"))
    recent = process(pending_row(@posted - 2, ref: "P-3"))

    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T16:20 Card 1234" ]))

    assert_not_includes [ first.id, second.id, recent.id ], booked.id
    assert recent.reload.transaction.pending?
  end

  test "without a pending on the purchase day the usual 8-day window still applies" do
    recent = process(pending_row(@posted - 2))

    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T16:20 Card 1234" ]))

    assert_equal recent.id, booked.id
  end

  test "without a purchase day nothing changes: a pending older than 8 days stays apart" do
    pending = process(pending_row(@purchase))
    booked = process(booked_row(remittance: [ "Card 1234 VISA Debit" ]))

    assert_not_equal pending.id, booked.id
  end

  test "a remittance date older than 30 days or after the posting is not a purchase day" do
    old = process(pending_row(@posted - 31, ref: "P-OLD"))
    booked = process(booked_row(ref: "B-OLD", remittance: [ "#{(@posted - 31).iso8601} invoice" ]))
    assert_not_equal old.id, booked.id

    future = process(pending_row(@posted - 9, ref: "P-FUT", amount: "7.50"))
    booked = process(booked_row(ref: "B-FUT", amount: "7.50", transaction_date: (@posted + 1).iso8601, remittance: [ "#{(@posted - 9).iso8601}" ]))
    assert_equal future.id, booked.id, "falls through to the remittance date"
  end

  test "a date later in the remittance text is not read" do
    pending = process(pending_row(@purchase))
    booked = process(booked_row(remittance: [ "Card 1234 #{@purchase.iso8601}" ]))

    assert_not_equal pending.id, booked.id
  end

  test "another pending of the amount in the 8-day window makes the purchase-day match ambiguous" do
    old = process(pending_row(@purchase, ref: "P-OLD"))
    recent = process(pending_row(@posted - 3, ref: "P-RECENT"))

    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T16:20 Card 1234" ]))

    assert_not_includes [ old.id, recent.id ], booked.id
  end

  test "a transaction_date on the posted day gives way to the remittance date" do
    pending = process(pending_row(@purchase))
    booked = process(booked_row(transaction_date: @posted.iso8601, remittance: [ "#{@purchase.iso8601}T16:20 Card 1234" ]))

    assert_equal pending.id, booked.id
  end

  test "a pending the user excluded on the purchase day stops the 8-day window from claiming another" do
    excluded = process(pending_row(@purchase, ref: "P-EXCL"))
    excluded.update!(excluded: true)
    recent = process(pending_row(@posted - 2, ref: "P-RECENT"))

    booked = process(booked_row(remittance: [ "#{@purchase.iso8601}T16:20 Card 1234" ]))

    assert_not_includes [ excluded.id, recent.id ], booked.id
    assert recent.reload.transaction.pending?
  end

  test "remittance as plain text and a transaction_date with time and zone are read" do
    pending = process(pending_row(@purchase, ref: "P-TXT"))
    booked = process(booked_row(remittance: "#{@purchase.iso8601}T16:20 Card 1234"))
    assert_equal pending.id, booked.id

    zoned = process(pending_row(@purchase, ref: "P-ZONE", amount: "8.00"))
    booked = process(booked_row(ref: "B-ZONE", amount: "8.00", transaction_date: "#{@purchase.iso8601}T23:30:00+00:00"))
    assert_equal zoned.id, booked.id
  end

  test "malformed dates are ignored and the 8-day window applies" do
    [ "2026-02-30T10:00 Card", "13.11.2026 Card", "", nil ].each_with_index do |remittance, i|
      amount = "#{i + 20}.00"
      recent = process(pending_row(@posted - 2, ref: "P-BAD-#{i}", amount: amount))
      booked = process(booked_row(ref: "B-BAD-#{i}", amount: amount, transaction_date: "not a date", remittance: remittance))
      assert_equal recent.id, booked.id, remittance.inspect
    end
  end

  private

    def process(row)
      EnableBankingEntry::Processor.new(row, enable_banking_account: @eb_account).process
    end

    def eb_entries
      @account.entries.where(source: "enable_banking")
    end

    def pending_row(day, ref: "P-#{day.iso8601}", amount: "14.20")
      { transaction_id: nil, entry_reference: ref, status: "PDNG", _pending: true,
        booking_date: day.iso8601, transaction_amount: { amount: amount, currency: "EUR" },
        credit_debit_indicator: "DBIT", creditor: { name: "Example Shop" },
        remittance_information: [ "#{day.iso8601}T15:20 Card 1234" ] }
    end

    def booked_row(ref: "B-1", amount: "14.20", transaction_date: nil, remittance: [])
      { transaction_id: nil, entry_reference: ref, status: "BOOK", booking_date: @posted.iso8601,
        transaction_date: transaction_date, transaction_amount: { amount: amount, currency: "EUR" },
        credit_debit_indicator: "DBIT", creditor: { name: "Example Settlement Bank" },
        remittance_information: remittance }
    end
end
