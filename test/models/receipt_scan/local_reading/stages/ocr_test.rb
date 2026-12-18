require "test_helper"

class ReceiptScan::LocalReading::Stages::OcrTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ReceiptPdfHelper

  setup do
    @family = families(:dylan_family)
    @admin = users(:family_admin)
    @account = accounts(:depository)
    @date = Date.current - 1
    use_no_ai
  end

  test "reads a photo with text recognition, less sure than the rule alone" do
    card = "4242" * 4
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng deu])
    ReceiptScan::Ocr.any_instance.expects(:read).returns(
      ReceiptScan::Ocr::Result.new(text: "Corner Bakery\nTOTAL 8.40 USD\nVISA #{card} 8.40\nDate #{@date.iso8601} 09:12", confidence: 0.8)
    )
    scan = upload_photo

    assert scan.reload.completed?, "a total confirmed by its payment line stays sure: 0.9 × 0.8"
    entry = scan.linked_transaction.entry
    assert_equal BigDecimal("8.40"), entry.amount
    assert_equal @date, entry.date
    assert_equal "Corner Bakery", entry.name
    assert_equal "local:ocr", scan.purchase.ai_metadata["read_with"]
  end

  test "a blurry photo's reading is applied for review" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng deu])
    ReceiptScan::Ocr.any_instance.stubs(:read).returns(
      ReceiptScan::Ocr::Result.new(text: "Corner Bakery\nTOTAL 8.40 USD\nDate #{@date.iso8601}", confidence: 0.6)
    )
    scan = upload_photo

    assert scan.reload.needs_review?
    assert_equal [ "incomplete_reading" ], scan.review_reasons.map { _1["reason"] }
    assert_equal BigDecimal("8.40"), scan.linked_transaction.entry.amount
  end

  test "recognizes a PDF only when it has no text layer" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng deu])
    ReceiptScan::Ocr.any_instance.expects(:read).returns(ReceiptScan::Ocr::Result.new(text: "Total 3.10 USD\nDate #{@date.iso8601}", confidence: 1.0))
    scan = upload(receipt_pdf([ "Page 1" ]))
    assert_equal BigDecimal("3.10"), scan.reload.linked_transaction.entry.amount

    ReceiptScan::Ocr.any_instance.expects(:read).never
    scan = upload(receipt_pdf([ "Corner Grocer", "Date #{@date.iso8601}", "Total 12.30 USD" ]))
    assert_equal "local:pdf_text", scan.reload.purchase.ai_metadata["read_with"]
  end

  test "without tesseract a photo waits for review as before" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns([])
    ReceiptScan::Ocr.any_instance.expects(:read).never

    assert_equal [ "ai_unavailable" ], upload_photo.reload.review_reasons.map { _1["reason"] }
  end

  test "a recognition that fails leaves the receipt to the AI, or for review" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng deu])
    ReceiptScan::Ocr.any_instance.stubs(:read).raises(ReceiptScan::Ocr::Error.new("ocr_failed"))

    scan = upload_photo

    assert scan.reload.needs_review?
    assert_match "ocr_failed", DebugLogEntry.where(source: ReceiptScan::LocalReading::Stages::Ocr.name).last.message
  end

  test "the account's currency isn't made less sure by a blurry photo" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng deu])
    ReceiptScan::Ocr.any_instance.stubs(:read).returns(
      ReceiptScan::Ocr::Result.new(text: "Corner Bakery\nTOTAL 8.40\nPaid 8.40\nDate #{@date.iso8601}", confidence: 0.9)
    )

    assert upload_photo.reload.completed?
  end

  test "a server with only another language's pack reads that language's users" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[fra osd])
    @admin.update!(locale: "fr")
    ReceiptScan::Ocr.any_instance.expects(:read).returns(ReceiptScan::Ocr::Result.new(text: "Total 3.10 USD\nDate #{@date.iso8601}", confidence: 1.0))

    assert_equal BigDecimal("3.10"), upload_photo.reload.linked_transaction.entry.amount
  end

  private
    def upload_photo
      upload(file_fixture("square-placeholder.png").binread, content_type: "image/png", filename: "photo.png")
    end

    def upload(data, content_type: "application/pdf", filename: "receipt.pdf")
      scan = ReceiptScan.create_from_upload!(family: @family, user: @admin, account: @account,
                                             uploads: [ uploaded_receipt(data, filename:, content_type:) ])
      perform_enqueued_jobs(only: Ai::GenerationJob)
      scan
    end
end
