require "test_helper"

# Payment references (reference_number, Czech and Slovak payment symbols) are
# kept out of the transaction name and stored on their own, without changing
# notes, identifiers or card-hold detection.
class EnableBankingEntry::ProcessorPaymentReferenceTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @account = accounts(:depository)
    item = EnableBankingItem.create!(
      family: @family,
      name: "Test Enable Banking",
      country_code: "CZ",
      application_id: "test_app_id",
      client_certificate: "test_cert"
    )
    @eb_account = EnableBankingAccount.create!(
      enable_banking_item: item,
      name: "Current account",
      uid: "eb_uid_reference",
      currency: "CZK"
    )
    AccountProvider.create!(account: @account, provider: @eb_account)
  end

  test "Czech payment symbols are not used as the name and are stored as the reference" do
    entry = process(
      reference_number: "/VS/2024001/KS/0308/SS/77",
      remittance_information: [ "/VS/2024001/KS/0308/SS/77", "Rent December" ]
    )

    assert_equal "Rent December", entry.name
    assert_equal "/VS/2024001/KS/0308/SS/77\nRent December", entry.notes
    assert_equal({ "reference_number" => "/VS/2024001/KS/0308/SS/77" }, entry.transaction.extra["enable_banking"])
  end

  test "a symbols-only remittance falls back to the bank transaction description" do
    entry = process(
      reference_number: "/VS/2024001/KS/0308",
      remittance_information: [ "/VS/2024001/KS/0308" ],
      bank_transaction_code: { description: "Payment" }
    )

    assert_equal "Payment", entry.name
    assert_equal "/VS/2024001/KS/0308", entry.notes
  end

  test "payment symbols in any order are skipped even without reference_number" do
    [ "/KS/0308 /VS/2024001", "/VS/2024001/SS//KS/0308", "/VS/2024001/", "/VS/2024001\u00A0/KS/0308" ].each do |symbols|
      entry = process(remittance_information: [ symbols, "Rent December" ])

      assert_equal "Rent December", entry.name, symbols
      assert_nil entry.transaction.extra&.dig("enable_banking", "reference_number"), symbols
    end
  end

  test "a reference-only remittance falls back to the transfer direction" do
    entry = process(reference_number: "/SS/77", remittance_information: [ "/SS/77" ])

    assert_equal "Outgoing Transfer", entry.name
    assert_equal "/SS/77", entry.notes
  end

  test "references of every scheme are skipped and stored with their scheme" do
    {
      "INTL" => "RF18 5390 0754 7034",
      "BERF" => "+++090/9337/55493+++",
      "FIRF" => "123\u00A0456\u00A01",
      "NORF" => "12345678903",
      "SEBG" => "4711123456",
      "SDDM" => "MANDATE-ABC-2024-01"
    }.each do |schema, reference|
      entry = process(
        reference_number: reference.gsub(/[[:space:]]/, ""),
        reference_number_schema: schema,
        remittance_information: [ reference, "Example payee" ]
      )

      assert_equal "Example payee", entry.name, schema
      assert_equal "#{reference}\nExample payee", entry.notes, schema
      assert_equal({ "reference_number" => reference.gsub(/[[:space:]]/, ""), "reference_number_schema" => schema },
        entry.transaction.extra["enable_banking"], schema)
    end
  end

  test "a line that carries the reference among other text is still a name candidate" do
    entry = process(
      reference_number: "RF18539007547034",
      reference_number_schema: "INTL",
      remittance_information: [ "Example Studio RF18539007547034" ]
    )

    assert_equal "Example Studio RF18539007547034", entry.name
  end

  test "a counterparty still names the transaction and the merchant" do
    entry = process(
      creditor: { name: "Example Utility" },
      reference_number: "/VS/2024001",
      remittance_information: [ "/VS/2024001", "Invoice 2024001" ]
    )

    assert_equal "Example Utility", entry.name
    assert_equal "Example Utility", entry.transaction.merchant&.name
  end

  test "an entry named after its symbols is renamed on the next sync unless the user changed the name" do
    tx = base(reference_number: "/VS/2024001/KS/0308", remittance_information: [ "/VS/2024001/KS/0308", "Rent December" ])
    entry = process(**tx)
    entry.update_columns(name: "/VS/2024001/KS/0308")

    process(**tx)
    assert_equal "Rent December", entry.reload.name

    entry.update!(name: "My rent")
    entry.lock_attr!(:name)
    process(**tx)
    assert_equal "My rent", entry.reload.name
  end

  test "reference_number does not change the identifier of a row without ids" do
    row = base(entry_reference: nil, creditor: { name: "Example Shop" }, remittance_information: [ "/VS/55", "Order 55" ])

    assert_equal EnableBankingEntry::Processor.compute_external_id(row),
      EnableBankingEntry::Processor.compute_external_id(row.merge(reference_number: "/VS/55", reference_number_schema: "INTL"))
  end

  test "card hold detection is unchanged by a reference line" do
    row = base(reference_number: "RF18539007547034", remittance_information: [ "RF18539007547034", "474836XXXXXX6879" ])

    assert_not EnableBankingEntry::Processor.masked_card_descriptor?(row)
  end

  private

    def base(**overrides)
      {
        entry_reference: "ref_#{SecureRandom.hex(6)}",
        transaction_id: nil,
        booking_date: Date.current.to_s,
        transaction_amount: { amount: "1250.00", currency: "CZK" },
        credit_debit_indicator: "DBIT",
        status: "BOOK"
      }.merge(overrides)
    end

    def process(**overrides)
      tx = base(**overrides)
      EnableBankingEntry::Processor.new(tx, enable_banking_account: @eb_account).process
      @account.entries.find_by!(source: "enable_banking", external_id: EnableBankingEntry::Processor.compute_external_id(tx))
    end
end
