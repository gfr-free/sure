# Text recognition (Tesseract) for photos and for PDFs without a text layer, read with
# ReceiptScan::TextParser.
class ReceiptScan::LocalReading::Stages::Ocr < ReceiptScan::LocalReading::Stage
  # A PDF with fewer letters and digits than this in its text layer is a scan.
  MIN_PDF_TEXT_CHARACTERS = 20

  def self.position = 40

  def self.source = "ocr"

  # Any language pack will do here; whether one suits the uploader is decided per receipt.
  def self.available? = ReceiptScan::Ocr.installed_languages.any?

  # Photos always; PDFs only when their text layer is (almost) empty, since a rendered copy of
  # real text reads no better than the text itself.
  def applicable?
    ReceiptScan::Ocr.available?(locale:) &&
      (file.image? || (file.pdf? && reading.pdf_text.scan(/[[:alnum:]]/).size < MIN_PDF_TEXT_CHARACTERS))
  end

  def read
    result = ReceiptScan::Ocr.new(locale:).read(file)
    text = text_reading(result.text)
    return nil if text.nil?

    # A misread character can turn a right-looking amount into a wrong one, so a field read from
    # a blurry photo counts as less certain than the rule alone. The currency may be the account's,
    # not read at all, and keeps its confidence.
    factor = result.confidence.clamp(0.5, 1.0)
    text.with(fields: text.fields.to_h do |field, value|
      [ field, field == "currency" ? value : value.merge(confidence: (value[:confidence] * factor).round(2)) ]
    end)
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
