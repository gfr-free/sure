# Text recognition (Tesseract) for photos and for PDFs without a text layer, read with
# ReceiptScan::TextParser.
class ReceiptScan::LocalReading::Stages::Ocr < ReceiptScan::LocalReading::Stage
  # A PDF with fewer letters and digits than this in its text layer is a scan.
  MIN_PDF_TEXT_CHARACTERS = 20

  def self.position = 40

  def self.source = "ocr"

  def self.available? = ReceiptScan::Ocr.available?

  # Photos always; PDFs only when their text layer is (almost) empty, since a rendered copy of
  # real text reads no better than the text itself.
  def applicable?
    file.image? || (file.pdf? && reading.pdf_text.scan(/[[:alnum:]]/).size < MIN_PDF_TEXT_CHARACTERS)
  end

  def read
    result = ReceiptScan::Ocr.new(locale:).read(file)
    text = text_reading(result.text)
    return nil if text.nil?

    # A misread character can turn a right-looking amount into a wrong one, so a field read from
    # a blurry photo counts as less certain than the rule alone.
    text.with(fields: text.fields.transform_values { _1.merge(confidence: (_1[:confidence] * result.confidence.clamp(0.5, 1.0)).round(2)) })
  rescue ReceiptScan::Ocr::Error, DocumentFile::Error => error
    # The code only, never text read from the receipt.
    DebugLogEntry.capture(category: "ai", level: "warn", message: "Receipt text recognition failed: #{error.try(:code) || error.class}",
                          source: self.class.name, family: scan.family, account: scan.account, user: scan.user,
                          metadata: { receipt_scan_id: scan.id })
    raise ReceiptScan::LocalReading::Error, "ocr_failed"
  end

  private
    def locale = scan.user&.locale.presence || scan.family.locale
end
