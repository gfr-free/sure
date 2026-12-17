# Reads a receipt's header data (merchant, date, total, currency) without AI, in stages from the
# most reliable source to the least. A stage is a ReceiptScan::LocalReading::Stage subclass in
# ReceiptScan::LocalReading::Stages. Stages run in the order of their `position`, and each fills
# only the fields the earlier ones left blank. A stage runs only while a field is still missing.
#
# ReceiptScan::Processor reads every receipt this way first. When the total and the date are
# read with confidence, the reading is applied and no AI model sees the receipt. Otherwise the
# receipt goes to the AI, and this reading is kept for when no AI model can read it.
class ReceiptScan::LocalReading
  Error = Class.new(StandardError)

  FIELDS = %w[merchant_name date amount currency].freeze
  # A field read with at least this confidence counts as sure: a labelled total or date, a
  # value from a signed or machine-readable source. A guess (the largest amount, the first
  # date) stays below it.
  SURE_CONFIDENCE = 0.6
  MAX_PAGES = Ai::Generations::ScanReceipt::MAX_PAGES
  # Parsing runs on at most this much text per page, so a page full of text can't make it slow.
  MAX_PAGE_TEXT_LENGTH = 20_000

  # fields: { "field" => { value:, confidence:, source: } }. read_with: the stages that read the
  # fields, as "local:<source>,…". document_kind and due_date may come from a stage too.
  # attributes: receipt_scans columns the stages set, saved whatever happens to the reading.
  Result = Data.define(:fields, :document_kind, :due_date, :attributes) do
    def sure? = %w[amount date].all? { (fields.dig(_1, :confidence) || 0) >= SURE_CONFIDENCE }

    def empty? = fields.empty?

    def read_with
      sources = fields.values.map { _1[:source] }.uniq
      "local:#{sources.join(",")}" if sources.any?
    end

    # The reading as ReceiptScan::Extraction.from_ai takes it. A total read here is a payment,
    # as Sure records an expense: positive.
    def value
      {
        "document_kind" => document_kind,
        "merchant" => fields.dig("merchant_name", :value),
        "nip" => nil,
        "date" => fields.dig("date", :value)&.iso8601,
        "due_date" => due_date&.iso8601,
        "total" => fields.dig("amount", :value)&.to_s("F"),
        "currency" => fields.dig("currency", :value),
        "payment_method" => "unknown",
        "vat_breakdown" => [],
        "line_items" => []
      }
    end

    # What ReceiptScan#local_reading stores: the value and what read it.
    def to_stored = { "value" => value, "read_with" => read_with, "sure" => sure? }
  end

  class << self
    def stages
      Rails.autoloaders.main.eager_load_namespace(Stages)
      Stages.constants.map { Stages.const_get(_1) }.select { _1.is_a?(Class) && _1 < Stage }.sort_by(&:position)
    end

    # Whether any stage can read receipts on this server.
    def available? = stages.any?(&:available?)
  end

  attr_reader :scan, :today, :fields

  # today: the family's date, which read dates are checked against.
  def initialize(scan, today:)
    @scan = scan
    @today = today
  end

  # Raises Error only when the file can't be read at all; a stage that fails after another read
  # something leaves that reading in place.
  def run
    @fields = {}
    @document_kind = nil
    @due_date = nil
    stages = self.class.stages
    attributes = stages.map(&:default_attributes).reduce({}, :merge)

    stages.each do |stage_class|
      stage = stage_class.new(self)
      reading = read(stage)
      next if reading.nil?

      merge(reading.fields, stage)
      attributes.merge!(reading.attributes)
      @document_kind ||= reading.document_kind
      @due_date ||= reading.due_date
    end

    Result.new(fields:, document_kind: @document_kind || "receipt", due_date: @due_date, attributes:)
  end

  def missing_fields = FIELDS - fields.keys

  def file
    @file ||= DocumentFile.new(scan.file.download, content_type: scan.file.content_type, filename: scan.file.filename.to_s)
  rescue ActiveStorage::FileNotFoundError
    raise Error, "file_missing"
  end

  # The PDF's text layer, its first pages only; "" for a photo.
  def pdf_text
    @pdf_text ||= file.text_pages.first(MAX_PAGES).map { _1.first(MAX_PAGE_TEXT_LENGTH) }.join("\n")
  end

  # The family's own merchants and the provider merchants on its transactions, longest first,
  # so "Corner Grocer Express" wins over "Corner Grocer".
  def merchant_names
    @merchant_names ||= begin
      family = scan.family
      family_names = family.merchants.pluck(:name)
      provider_names = Merchant.where(id: family.transactions.where.not(merchant_id: nil).select(:merchant_id)).pluck(:name)
      (family_names + provider_names).compact.uniq.sort_by { -_1.length }
    end
  end

  # The fields ReceiptScan::TextParser finds in `text`.
  def parse_text(text)
    ReceiptScan::TextParser.parse(text, currency_hint: scan.account.currency, merchant_names:, today:)
  end

  private
    def read(stage)
      return nil unless stage.wanted?

      stage.read
    rescue Error
      raise if fields.empty?

      nil
    end

    def merge(read, stage)
      # The currency belongs to the amount: a stage that reads both also decides the currency an
      # earlier stage only guessed.
      fields.delete("currency") if read.key?("amount") && read.key?("currency") && !fields.key?("amount")

      read.slice(*FIELDS).each do |field, value|
        next if fields.key?(field) && !stage.replaces?(field, fields[field])

        value = value.merge(value: ReceiptScan::TextParser.mask(value[:value])) if field == "merchant_name"
        fields[field] = value.merge(source: stage.source)
      end
    end
end
