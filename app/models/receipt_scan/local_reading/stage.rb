# One way of reading a receipt without AI, run by ReceiptScan::LocalReading. A stage is a
# subclass in ReceiptScan::LocalReading::Stages that sets `position` (lower runs first:
# e-invoices, then codes, then text, then text recognition) and `source` (what read_with and the
# purchase's metadata name it), and implements #read.
#
# #read returns a Reading, or nil when it found nothing. It raises ReceiptScan::LocalReading::Error
# for a file it can't read.
class ReceiptScan::LocalReading::Stage
  # fields maps a field of ReceiptScan::LocalReading::FIELDS to { value:, confidence: } (0 to 1).
  # attributes sets further receipt_scans columns the stage owns (see default_attributes).
  Reading = Data.define(:fields, :document_kind, :due_date, :attributes) do
    def initialize(fields: {}, document_kind: nil, due_date: nil, attributes: {})
      super
    end
  end

  class << self
    def position = raise(NotImplementedError, "#{name} must define .position")

    def source = raise(NotImplementedError, "#{name} must define .source")

    # The receipt_scans columns this stage writes, with the value they get when it reads
    # nothing, so reading a receipt again never keeps a stale value.
    def default_attributes = {}

    # Whether this server has what the stage needs (a program, a language pack).
    def available? = true

    # Whether the stage can read files of this type.
    def reads?(_content_type) = true
  end

  attr_reader :reading

  delegate :scan, :file, to: :reading

  def initialize(reading)
    @reading = reading
  end

  def source = self.class.source

  # Whether the stage can read this kind of file at all.
  def applicable? = true

  # Whether running is worth it, given what the earlier stages read.
  def wanted? = self.class.available? && applicable? && reading.missing_fields.any?

  # Whether this stage's value replaces the one an earlier stage read.
  def replaces?(_field, _earlier) = false

  def read = raise(NotImplementedError, "#{self.class.name} must define #read")

  private
    def text_reading(text)
      return nil if text.blank?

      Reading.new(fields: reading.parse_text(text))
    end
end
