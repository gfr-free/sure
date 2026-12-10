require "test_helper"

# Where an ASPSP has no identifiers of its own, Enable Banking derives
# entry_reference from the booking date and the row's position within that day.
# A bank that corrects a booking date, or reorders a day, sends booked rows
# again under different references.
class EnableBankingItem::ImporterRedatedReferencesTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @account = accounts(:depository)

    @enable_banking_item = EnableBankingItem.create!(
      family: @family,
      name: "Test EB",
      country_code: "FI",
      application_id: "test_app_id",
      client_certificate: "test_cert",
      session_id: "test_session",
      session_expires_at: 1.day.from_now,
      sync_start_date: 1.month.ago.to_date
    )
    @enable_banking_account = EnableBankingAccount.create!(
      enable_banking_item: @enable_banking_item,
      name: "Current Account",
      uid: "hash_redated_references_test",
      account_id: "uuid-redated-1234",
      currency: "EUR"
    )
    AccountProvider.create!(account: @account, provider: @enable_banking_account)

    @provider = mock()
    @importer = EnableBankingItem::Importer.new(@enable_banking_item, enable_banking_provider: @provider)
    @importer.stubs(:include_pending?).returns(false)
    @start_date = 1.month.ago.to_date
    @importer.stubs(:determine_sync_start_date).returns(@start_date)
  end

  # A reference derived from the booking date and the position within that day.
  def derived_tx(date:, position:, amount:, counterparty:, direction: "DBIT", status: "BOOK")
    {
      entry_reference: "#{date}.#{position}",
      booking_date: date.to_s,
      transaction_amount: { amount: amount, currency: "EUR" },
      credit_debit_indicator: direction,
      creditor: { name: counterparty },
      remittance_information: [ "Payment #{counterparty}" ],
      status: status
    }
  end

  def sync_and_process(booked, truncated: false, window_start: nil)
    @importer.stubs(:fetch_paginated_transactions)
             .with(@enable_banking_account, has_entry(transaction_status: "BOOK")).returns([ booked, truncated, window_start ])
    @importer.stubs(:fetch_paginated_transactions)
             .with(@enable_banking_account, has_entry(transaction_status: "PDNG")).returns([ [], false ])
    @importer.send(:fetch_and_store_transactions, @enable_banking_account)
    @enable_banking_account.reload
    EnableBankingAccount::Transactions::Processor.new(@enable_banking_account).process
  end

  def entries = @account.entries.where(source: "enable_banking")

  def categorize(entry, name)
    category = @family.categories.create!(name: "#{name} #{SecureRandom.hex(3)}")
    entry.entryable.update!(category: category)
    category
  end

  test "a corrected booking date updates the entry instead of adding a second one" do
    sync_and_process([ derived_tx(date: 5.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])
    entry = entries.sole
    category = categorize(entry, "Food")

    sync_and_process([ derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])

    assert_equal entry.id, entries.sole.id
    entry.reload
    assert_equal 4.days.ago.to_date, entry.date
    assert_equal "enable_banking_#{4.days.ago.to_date}.1", entry.external_id
    assert_equal "#{4.days.ago.to_date}.1", entry.entryable.provider_entry_reference
    assert_equal category.id, entry.entryable.category_id
    assert_equal 1, @enable_banking_account.raw_transactions_payload.count, "the superseded row leaves the snapshot"

    sync_and_process([ derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])
    assert_equal entry.id, entries.sole.id
  end

  test "swapped positions within a day keep each entry with its own movement" do
    day = 3.days.ago.to_date
    sync_and_process([
      derived_tx(date: day, position: 1, amount: "10.00", counterparty: "Coffee"),
      derived_tx(date: day, position: 2, amount: "80.00", counterparty: "Fuel")
    ])
    coffee = categorize(entries.find_by!(amount: 10), "Coffee")
    fuel = categorize(entries.find_by!(amount: 80), "Fuel")

    sync_and_process([
      derived_tx(date: day, position: 1, amount: "80.00", counterparty: "Fuel"),
      derived_tx(date: day, position: 2, amount: "10.00", counterparty: "Coffee")
    ])

    assert_equal 2, entries.count
    assert_equal coffee.id, entries.find_by!(amount: 10).entryable.category_id
    assert_equal fuel.id, entries.find_by!(amount: 80).entryable.category_id
    assert_equal "enable_banking_#{day}.2", entries.find_by!(amount: 10).external_id
  end

  test "a row inserted earlier in a day shifts the others without moving annotations" do
    day = 3.days.ago.to_date
    sync_and_process([
      derived_tx(date: day, position: 1, amount: "10.00", counterparty: "Coffee"),
      derived_tx(date: day, position: 2, amount: "80.00", counterparty: "Fuel")
    ])
    coffee = categorize(entries.find_by!(amount: 10), "Coffee")
    fuel = categorize(entries.find_by!(amount: 80), "Fuel")

    sync_and_process([
      derived_tx(date: day, position: 1, amount: "5.00", counterparty: "Kiosk"),
      derived_tx(date: day, position: 2, amount: "10.00", counterparty: "Coffee"),
      derived_tx(date: day, position: 3, amount: "80.00", counterparty: "Fuel")
    ])

    assert_equal 3, entries.count
    assert_equal coffee.id, entries.find_by!(amount: 10).entryable.category_id
    assert_equal fuel.id, entries.find_by!(amount: 80).entryable.category_id
    assert_nil entries.find_by!(amount: 5).entryable.category_id
  end

  test "a corrected date that takes over another row's position keeps both movements" do
    earlier = 6.days.ago.to_date
    later = 5.days.ago.to_date
    sync_and_process([
      derived_tx(date: earlier, position: 1, amount: "42.50", counterparty: "Bakery"),
      derived_tx(date: later, position: 1, amount: "15.00", counterparty: "Pharmacy")
    ])
    bakery = categorize(entries.find_by!(amount: 42.5), "Food")
    pharmacy = categorize(entries.find_by!(amount: 15), "Health")

    sync_and_process([
      derived_tx(date: later, position: 1, amount: "42.50", counterparty: "Bakery"),
      derived_tx(date: later, position: 2, amount: "15.00", counterparty: "Pharmacy")
    ])

    assert_equal 2, entries.count
    assert_equal bakery.id, entries.find_by!(amount: 42.5).entryable.category_id
    assert_equal later, entries.find_by!(amount: 42.5).date
    assert_equal pharmacy.id, entries.find_by!(amount: 15).entryable.category_id
  end

  test "a repeated payment on another day stays separate while the first is still returned" do
    sync_and_process([ derived_tx(date: 6.days.ago.to_date, position: 1, amount: "9.99", counterparty: "Streaming") ])
    sync_and_process([
      derived_tx(date: 6.days.ago.to_date, position: 1, amount: "9.99", counterparty: "Streaming"),
      derived_tx(date: 5.days.ago.to_date, position: 1, amount: "9.99", counterparty: "Streaming")
    ])

    assert_equal 2, entries.count
  end

  test "a truncated fetch does not pair rows it may not have covered" do
    sync_and_process([ derived_tx(date: 5.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])

    sync_and_process([ derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ], truncated: true)

    assert_equal 2, entries.count
  end

  test "a shift beyond the overlap window is not read as a correction" do
    sync_and_process([ derived_tx(date: 12.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])

    sync_and_process([ derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])

    assert_equal 2, entries.count
  end

  test "a stored row outside the fetched window is not taken as vanished" do
    sync_and_process([ derived_tx(date: 5.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])
    @importer.stubs(:determine_sync_start_date).returns(4.days.ago.to_date)

    sync_and_process([ derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])

    assert_equal 2, entries.count
  end

  test "a row in the other direction is not taken as the corrected one" do
    sync_and_process([ derived_tx(date: 5.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])

    sync_and_process([ derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery", direction: "CRDT") ])

    assert_equal 2, entries.count
  end

  test "an ambiguous correction is left alone and logged" do
    sync_and_process([
      derived_tx(date: 6.days.ago.to_date, position: 1, amount: "3.20", counterparty: "Bus"),
      derived_tx(date: 5.days.ago.to_date, position: 1, amount: "3.20", counterparty: "Bus")
    ])
    assert_equal 2, entries.count

    assert_difference -> { DebugLogEntry.where(provider_key: "enable_banking", category: "provider_sync_warning").count }, 1 do
      sync_and_process([ derived_tx(date: 4.days.ago.to_date, position: 1, amount: "3.20", counterparty: "Bus") ])
    end

    assert_equal 3, entries.count, "neither stored bus fare is chosen over the other"
  end

  test "a stored row outside the window the ASPSP actually served is not taken as vanished" do
    sync_and_process([ derived_tx(date: 5.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ])

    # The ASPSP rejected the requested period and the provider retried from a later date_from.
    sync_and_process([ derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery") ],
                     window_start: 4.days.ago.to_date)

    assert_equal 2, entries.count
  end

  test "rows carrying the ASPSP's own transaction_id are not paired by content" do
    stored = derived_tx(date: 5.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery").merge(transaction_id: "bank-a")
    sync_and_process([ stored ])

    fetched = derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery").merge(transaction_id: "bank-b")
    sync_and_process([ fetched ])

    assert_equal 2, entries.count
  end

  test "identical stored rows that both vanish make a single arrival ambiguous" do
    row = derived_tx(date: 5.days.ago.to_date, position: 1, amount: "3.20", counterparty: "Bus")
    stored = [ row, row.deep_dup ]
    arrival = derived_tx(date: 4.days.ago.to_date, position: 1, amount: "3.20", counterparty: "Bus")
    ids_by_row = {}.compare_by_identity
    ids_by_row[stored.first] = "enable_banking_old_1"
    ids_by_row[stored.second] = "enable_banking_old_2"
    ids_by_row[arrival] = "enable_banking_new"

    pairs = @importer.send(:redated_pairs, @enable_banking_account, stored, [ arrival ], [], ids_by_row, @start_date)

    assert_empty pairs, "equal stored rows must each count as a candidate for the arrival"
  end

  test "pending rows never take part in a redated pairing" do
    stored_pending = derived_tx(date: 5.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery", status: "PDNG")
    stored_booked = derived_tx(date: 5.days.ago.to_date, position: 2, amount: "42.50", counterparty: "Bakery")
    fetched_pending = derived_tx(date: 4.days.ago.to_date, position: 1, amount: "42.50", counterparty: "Bakery").merge(_pending: true)
    ids_by_row = {}.compare_by_identity
    ids_by_row[stored_pending] = "enable_banking_pending_old"
    ids_by_row[stored_booked] = "enable_banking_booked_old"
    ids_by_row[fetched_pending] = "enable_banking_pending_new"

    pairs = @importer.send(:redated_pairs, @enable_banking_account, [ stored_pending, stored_booked ], [ fetched_pending ], [], ids_by_row, @start_date)

    assert_empty pairs, "a pending row is provisional and settles through the pending flow"
  end

  test "a rename onto an id a staying entry still holds is skipped" do
    day = 3.days.ago.to_date
    sync_and_process([
      derived_tx(date: day, position: 1, amount: "10.00", counterparty: "Coffee"),
      derived_tx(date: day, position: 2, amount: "80.00", counterparty: "Fuel")
    ])
    coffee_entry = entries.find_by!(amount: 10)
    fuel_entry = entries.find_by!(amount: 80)
    stored = @enable_banking_account.raw_transactions_payload
    coffee_row = stored.find { |row| row.with_indifferent_access[:entry_reference] == "#{day}.1" }

    # Coffee rotates onto Fuel's reference while Fuel's entry is not renamed away.
    @importer.send(
      :rekey_rotated_identifiers!, @enable_banking_account, stored,
      [ derived_tx(date: day, position: 2, amount: "10.00", counterparty: "Coffee") ], [ coffee_row ],
      [ derived_tx(date: day, position: 2, amount: "10.00", counterparty: "Coffee") ]
    )

    assert_equal "enable_banking_#{day}.1", coffee_entry.reload.external_id
    assert_equal "enable_banking_#{day}.2", fuel_entry.reload.external_id
  end
end
