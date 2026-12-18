require "test_helper"

class ReceiptScan::LocalReading::Stages::QrTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ReceiptQrHelper

  setup do
    @family = families(:dylan_family)
    @admin = users(:family_admin)
    @member = users(:family_member)
    @account = accounts(:depository)
    @account.update!(currency: "EUR")
    accounts(:credit_card).update!(currency: "EUR")
    use_no_ai
    travel_to Time.zone.parse("2026-11-22 12:00")
  end

  test "a till receipt's QR code on a photo gives a sure total and date" do
    require_qr_tools!
    scan = upload(receipt_qr_png(german_till_payload))

    assert scan.reload.completed?
    entry = scan.linked_transaction.entry
    assert_equal BigDecimal("11.59"), entry.amount
    assert_equal Date.new(2026, 11, 20), entry.date
    assert_equal "local:qr", scan.purchase.ai_metadata["read_with"]
    assert_equal "receipt", scan.purchase.document_kind
    assert_equal [ "tse" ], scan.merchant_identifiers.map { _1["kind"] }
  end

  test "a GiroCode on an invoice names the payee" do
    require_qr_tools!
    scan = upload(receipt_qr_png(epc_payload))

    assert_equal "Stadtwerke Demo GmbH", scan.reload.linked_transaction.entry.name
    assert_equal BigDecimal("86.40"), scan.linked_transaction.entry.amount
    assert_equal "invoice", scan.purchase.document_kind
    assert scan.merchant_identifiers.none? { _1.to_s.include?("2051") }, "the IBAN is stored only inside a digest"
  end

  test "a receipt from a till seen before gets the merchant of the earlier receipt's transaction" do
    require_qr_tools!
    first = upload(receipt_qr_png(german_till_payload))
    # A merchant set later, by hand or by a rule, counts.
    first.linked_transaction.update!(merchant: merchants(:amazon))

    second = upload(receipt_qr_png(german_till_payload(gross: "2.10_0.00_0.00_0.00_0.00")))
    assert_equal "Amazon", second.reload.linked_transaction.entry.name
    assert_equal BigDecimal("2.10"), second.linked_transaction.entry.amount

    other_till = upload(receipt_qr_png(german_till_payload(serial: "KASSE-02")))
    assert_equal I18n.t("receipt_scans.fallback_name"), other_till.reload.linked_transaction.entry.name
  end

  test "a receipt that needs review teaches no merchant" do
    require_qr_tools!
    first = upload(receipt_qr_png(german_till_payload))
    first.linked_transaction.update!(merchant: merchants(:amazon))
    first.flag!(:items_total_mismatch)

    second = upload(receipt_qr_png(german_till_payload(gross: "2.10_0.00_0.00_0.00_0.00")))
    assert_equal I18n.t("receipt_scans.fallback_name"), second.reload.linked_transaction.entry.name
  end

  test "a learned merchant only comes from accounts the uploader can see" do
    require_qr_tools!
    first = upload(receipt_qr_png(german_till_payload), account: accounts(:credit_card))
    first.linked_transaction.update!(merchant: merchants(:amazon))

    AccountShare.where(account: accounts(:credit_card), user: @member).delete_all
    member_scan = upload(receipt_qr_png(german_till_payload(gross: "1.00_0.00_0.00_0.00_0.00")), user: @member)
    assert_equal I18n.t("receipt_scans.fallback_name"), member_scan.reload.linked_transaction.entry.name

    admin_scan = upload(receipt_qr_png(german_till_payload(gross: "3.00_0.00_0.00_0.00_0.00")))
    assert_equal "Amazon", admin_scan.reload.linked_transaction.entry.name
  end

  test "without zbar the receipt is read from its other stages" do
    ReceiptScan::ExternalCommand.stubs(:available?).returns(false)
    scan = upload(receipt_qr_png(german_till_payload))

    assert scan.reload.needs_review?
    assert_empty scan.merchant_identifiers
  end

  private
    def upload(png, user: @admin, account: @account)
      file = Rack::Test::UploadedFile.new(StringIO.new(png), "image/png", true, original_filename: "photo.png")
      scan = ReceiptScan.create_from_upload!(family: @family, user:, account:, uploads: [ file ])
      perform_enqueued_jobs(only: Ai::GenerationJob)
      scan
    end
end
