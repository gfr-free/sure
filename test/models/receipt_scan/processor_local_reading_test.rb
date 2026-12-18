require "test_helper"

class ReceiptScan::ProcessorLocalReadingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ReceiptPdfHelper

  setup do
    @family = families(:dylan_family)
    @user = users(:family_admin)
    @account = accounts(:depository)
    @date = Date.current - 2.days
    use_ai_routes
  end

  test "a receipt read with confidence without AI is applied and never sent to a model" do
    requests = stub_ai(:scan_receipt, returns: receipt_ai_answer)
    scan = upload(receipt_pdf([ "Corner Grocer", "Date #{@date.iso8601}", "Total 12.30 USD" ]))

    process

    assert scan.reload.completed?
    assert_empty requests
    entry = scan.linked_transaction.entry
    assert_equal "Corner Grocer", entry.name
    assert_equal BigDecimal("12.30"), entry.amount
    assert_equal @date, entry.date
    assert_equal "local:pdf_text", scan.purchase.ai_metadata["read_with"]
    assert_nil scan.purchase.ai_metadata["model"]
    assert_empty scan.purchase.items
  end

  test "a reading that isn't sure goes to the AI, which decides" do
    requests = stub_ai(:scan_receipt, returns: receipt_ai_answer(date: @date.iso8601))
    scan = upload(receipt_pdf([ "Corner Grocer", "Cheese 12.30" ]))

    process

    assert_equal 1, requests.size
    assert scan.reload.completed?
    assert_equal BigDecimal("50"), scan.linked_transaction.entry.amount
    assert_equal "Corner Grocer", scan.local_reading.dig("value", "merchant")
  end

  test "when the AI fails, what was read without it is applied for the user to check" do
    stub_ai(:scan_receipt, raises: Ai::Error::Unavailable.new(:no_route))
    scan = upload(receipt_pdf([ "Corner Grocer", "Date #{@date.iso8601}", "Cheese 12.30" ]))

    process

    assert scan.reload.needs_review?
    assert_includes scan.review_reasons.map { _1["reason"] }, "incomplete_reading"
    entry = scan.linked_transaction.entry
    assert_equal BigDecimal("12.30"), entry.amount
    assert_equal @date, entry.date
  end

  test "an AI failure is logged although the reading without AI is applied" do
    stub_ai(:scan_receipt, raises: Ai::Error::Unavailable.new(:no_route))
    scan = upload(receipt_pdf([ "Corner Grocer", "Date #{@date.iso8601}", "Cheese 12.30" ]))

    assert_difference -> { DebugLogEntry.where(category: "ai", source: "ReceiptScan::Processor").count }, 1 do
      process
    end

    assert scan.reload.needs_review?
    log = DebugLogEntry.where(source: "ReceiptScan::Processor").order(:created_at).last
    assert_equal scan.id, log.metadata["receipt_scan_id"]
  end

  test "without any AI, what was read is applied and flagged when it isn't sure" do
    use_no_ai
    scan = upload(receipt_pdf([ "Corner Grocer", "Date #{@date.iso8601}", "Cheese 12.30" ]))

    process

    assert scan.reload.needs_review?
    assert_equal [ "incomplete_reading" ], scan.review_reasons.map { _1["reason"] }
    assert_equal BigDecimal("12.30"), scan.linked_transaction.entry.amount
  end

  test "without any AI, a sure reading completes the scan" do
    use_no_ai
    scan = upload(receipt_pdf([ "Corner Grocer", "Date #{@date.iso8601}", "Total 12.30 USD" ]))

    process

    assert scan.reload.completed?
    assert_equal BigDecimal("12.30"), scan.linked_transaction.entry.amount
  end

  test "a total in another currency than the account's is checked by the AI" do
    requests = stub_ai(:scan_receipt, returns: receipt_ai_answer(date: @date.iso8601))
    upload(receipt_pdf([ "Corner Grocer", "Date #{@date.iso8601}", "Total 12.30 EUR" ]))

    process

    assert_equal 1, requests.size
  end

  test "a retried AI run doesn't read the file again" do
    scan = upload(receipt_pdf([ "Corner Grocer", "Cheese 12.30" ]))
    stub_ai(:scan_receipt, returns: receipt_ai_answer)
    ReceiptScan::LocalReading.any_instance.expects(:run).once.returns(
      ReceiptScan::LocalReading::Result.new(fields: {}, document_kind: "receipt", due_date: nil, attributes: {})
    )

    2.times { assert_not_nil ReceiptScan::Processor.new(scan.reload).ai_generation }

    assert_equal({}, scan.reload.local_reading)
  end

  private
    def upload(pdf)
      ReceiptScan.create_from_upload!(family: @family, user: @user, account: @account, uploads: [ uploaded_receipt(pdf) ])
    end

    def process
      perform_enqueued_jobs(only: Ai::GenerationJob)
    end
end
