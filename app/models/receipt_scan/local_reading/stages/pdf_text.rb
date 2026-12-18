# The text layer of a PDF, read with ReceiptScan::TextParser.
class ReceiptScan::LocalReading::Stages::PdfText < ReceiptScan::LocalReading::Stage
  def self.position = 30

  def self.source = "pdf_text"

  def self.reads?(content_type) = content_type == DocumentFile::PDF

  def applicable? = file.pdf?

  def read = text_reading(reading.pdf_text)
end
