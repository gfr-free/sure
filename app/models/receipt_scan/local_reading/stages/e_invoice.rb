# The e-invoice XML embedded in a ZUGFeRD or Factur-X PDF (ReceiptScan::EInvoice). An e-invoice
# is the invoice itself, so what it says is certain and runs before anything read from the
# printed copy.
class ReceiptScan::LocalReading::Stages::EInvoice < ReceiptScan::LocalReading::Stage
  def self.position = 10

  def self.source = "einvoice"

  def self.reads?(content_type) = content_type == DocumentFile::PDF

  def applicable? = file.pdf?

  def read
    fields = parse
    return nil if fields.blank?

    Reading.new(fields:, document_kind: "invoice", due_date: fields.dig("due_date", :value))
  end

  private
    # A PDF the e-invoice reader trips over may still have a readable text layer, so an
    # unexpected error is logged and the next stage runs.
    def parse
      ReceiptScan::EInvoice.from_pdf(file.data)
    rescue StandardError => error
      DebugLogEntry.capture(category: "ai", level: "warn", message: "Receipt e-invoice stage failed: #{error.class}",
                            source: self.class.name, family: scan.family, account: scan.account, user: scan.user,
                            metadata: { receipt_scan_id: scan.id })
      nil
    end
end
