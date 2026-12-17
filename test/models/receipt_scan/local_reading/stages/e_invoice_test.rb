require "test_helper"

class ReceiptScan::LocalReading::Stages::EInvoiceTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ReceiptPdfHelper

  setup do
    @family = families(:dylan_family)
    @user = users(:family_admin)
    @account = accounts(:depository)
    @account.update!(currency: "EUR")
    use_ai_routes
    travel_to Date.new(2026, 11, 22)
  end

  test "a ZUGFeRD invoice is read from its XML and never sent to a model" do
    requests = stub_ai(:scan_receipt, returns: receipt_ai_answer)
    printed = [ "Something else entirely", "Total 999.00 EUR", "Date 01.11.2026" ]
    scan = upload(receipt_pdf(printed, attachments: { "factur-x.xml" => e_invoice_xml("cii_invoice") }))

    perform_enqueued_jobs(only: Ai::GenerationJob)

    assert_empty requests
    assert scan.reload.completed?
    entry = scan.linked_transaction.entry
    assert_equal "Demo Supplies GmbH", entry.name
    assert_equal BigDecimal("119.00"), entry.amount
    assert_equal Date.new(2026, 11, 5), entry.date
    assert_equal "invoice", scan.purchase.document_kind
    assert_equal Date.new(2026, 11, 19), scan.purchase.due_on
    assert_equal "local:einvoice", scan.purchase.ai_metadata["read_with"]
  end

  test "a credit note is money coming back" do
    xml = e_invoice_xml("cii_invoice").sub("<ram:TypeCode>380", "<ram:TypeCode>381")
    scan = upload(receipt_pdf([ "Credit note" ], attachments: { "factur-x.xml" => xml }))

    perform_enqueued_jobs(only: Ai::GenerationJob)

    assert_equal BigDecimal("-119.00"), scan.reload.linked_transaction.entry.amount
  end

  test "a PDF without an e-invoice is read from its text" do
    scan = upload(receipt_pdf([ "Corner Grocer", "Date 20.11.2026", "Total 12.30 EUR" ]))

    perform_enqueued_jobs(only: Ai::GenerationJob)

    assert_equal "local:pdf_text", scan.reload.purchase.ai_metadata["read_with"]
    assert_equal "receipt", scan.purchase.document_kind
  end

  private
    def upload(pdf)
      ReceiptScan.create_from_upload!(family: @family, user: @user, account: @account, uploads: [ uploaded_receipt(pdf) ])
    end
end
