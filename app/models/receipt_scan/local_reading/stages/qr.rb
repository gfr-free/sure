# QR codes on photos and PDFs (ReceiptScan::QrReader, ReceiptScan::QrParser): till receipts
# (DSFinV-K in Germany, RKSV in Austria) and transfer codes (GiroCode/EPC, Swiss QR-bill).
#
# A code that identifies the till or the payee is stored on the scan as a digest. A later receipt
# from the same till then gets the merchant of an earlier one that was read without review.
class ReceiptScan::LocalReading::Stages::Qr < ReceiptScan::LocalReading::Stage
  # The merchant of an earlier receipt from the same till or payee beats a name printed in a
  # transfer code.
  LEARNED_MERCHANT_CONFIDENCE = 0.95

  def self.position = 20

  def self.source = "qr"

  def self.available? = ReceiptScan::QrReader.available?

  def self.default_attributes = { merchant_identifiers: [] }

  def read
    payloads = ReceiptScan::QrReader.read(file)
    return nil if payloads.empty?

    result = ReceiptScan::QrParser.parse(payloads, timezone: scan.family.timezone)
    fields = result.fields.dup
    if (merchant = learned_merchant(result.identifiers))
      fields["merchant_name"] = { value: merchant, confidence: LEARNED_MERCHANT_CONFIDENCE }
    end
    document_kind = result.identifiers.any? { _1["kind"] == "payee" } && result.identifiers.none? { _1["kind"].in?(%w[tse rksv]) } ? "invoice" : "receipt"

    Reading.new(fields:, document_kind:, attributes: { merchant_identifiers: result.identifiers })
  rescue ReceiptScan::ExternalCommand::Error => error
    # Without the QR stage the receipt is still read from its text.
    DebugLogEntry.capture(category: "ai", level: "warn", message: "Receipt QR stage skipped: #{error.class}",
                          source: self.class.name, family: scan.family, account: scan.account, user: scan.user,
                          metadata: { receipt_scan_id: scan.id })
    nil
  end

  private
    # The merchant of the latest receipt from the same till or payee that was read without
    # review, as its transaction names it now: a merchant set later by hand or by a rule counts.
    # Only receipts on accounts the uploader can see are consulted.
    def learned_merchant(identifiers)
      digests = Array(identifiers).filter_map { _1["digest"].presence }
      return nil if digests.empty? || scan.user.nil?

      earlier = ReceiptScan.completed
        .where(family_id: scan.family_id, account_id: scan.user.accessible_accounts.select(:id))
        .where.not(id: scan.id)
        .where("receipt_scans.merchant_identifiers @> ANY (ARRAY[?]::jsonb[])", digests.map { [ { digest: _1 } ].to_json })
        .order(updated_at: :desc)
        .first
      transaction = earlier&.linked_transaction
      return nil unless transaction&.entry

      transaction.merchant&.name.presence || named_by_user(transaction.entry.name)
    end

    # A name Sure gave the transaction while the receipt had none is no merchant.
    def named_by_user(name)
      name unless name.in?(%w[placeholder_name fallback_name failed_name].map { I18n.t("receipt_scans.#{_1}") })
    end
end
