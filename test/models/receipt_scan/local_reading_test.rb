require "test_helper"

class ReceiptScan::LocalReadingTest < ActiveSupport::TestCase
  include ReceiptPdfHelper

  setup do
    @family = families(:dylan_family)
    @user = users(:family_admin)
    @account = accounts(:depository)
    @today = Date.current
  end

  test "reads a PDF's text layer and is sure of a labelled total and date" do
    result = read(receipt_pdf([ "Corner Grocer", "Date #{@today.iso8601}", "Total 12.30 USD" ]))

    assert result.sure?
    assert_equal "local:pdf_text", result.read_with
    assert_equal "receipt", result.document_kind
    value = result.value
    assert_equal "Corner Grocer", value["merchant"]
    assert_equal @today.iso8601, value["date"]
    assert_equal "12.3", value["total"]
    assert_equal "USD", value["currency"]
    assert_equal [], value["line_items"]
    assert_equal BigDecimal("12.30"), ReceiptScan::Extraction.from_ai(value).total
  end

  test "a guessed total is not sure" do
    result = read(receipt_pdf([ "Corner Grocer", "Cheese 12.30" ]))

    assert_equal BigDecimal("12.30"), result.fields["amount"][:value]
    assert_not result.sure?
  end

  test "a photo has no text layer to read" do
    scan = scan_for(File.binread(file_fixture("receipts/rotated.jpg")), "image/jpeg", "photo.jpg")
    result = ReceiptScan::LocalReading.new(scan, today: @today).run

    assert result.empty?
    assert_nil result.read_with
  end

  test "card numbers and IBANs in a merchant line are masked" do
    result = read(receipt_pdf([ "Shop DE89370400440532013000", "Date #{@today.iso8601}", "Total 5.00 USD" ]))

    assert_no_match "370400440532013000", result.value["merchant"]
  end

  test "stages run in the order of their position and fill only what is missing" do
    positions = ReceiptScan::LocalReading.stages.map(&:position)
    assert_equal positions.sort, positions
    assert_includes ReceiptScan::LocalReading.stages, ReceiptScan::LocalReading::Stages::PdfText
  end

  private
    def read(pdf)
      ReceiptScan::LocalReading.new(scan_for(pdf, "application/pdf", "receipt.pdf"), today: @today).run
    end

    def scan_for(data, content_type, filename)
      scan = ReceiptScan.create!(family: @family, account: @account, user: @user)
      scan.file.attach(io: StringIO.new(data), content_type:, filename:)
      scan
    end
end
