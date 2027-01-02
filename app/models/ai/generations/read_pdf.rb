# What an uploaded PDF is and what it says: its document type, a summary and the
# statement's key figures, from the first batch of its pages.
class Ai::Generations::ReadPdf < Ai::Generation
  include Ai::PdfReading::Pages

  feature :extract_pdf
  prompt "read_pdf"
  schema_name "document_analysis"

  CONTRACT_FIELDS = {
    name: NULLABLE_STRING, provider: NULLABLE_STRING, kind: NULLABLE_STRING, started_on: NULLABLE_STRING,
    minimum_term_months: { type: %w[integer null] }, notice_period_value: { type: %w[integer null] },
    notice_period_unit: NULLABLE_STRING, notice_anchor: NULLABLE_STRING, renewal_period_months: { type: %w[integer null] },
    renewal_anchor_on: NULLABLE_STRING, ends_on: NULLABLE_STRING, premium_amount: NULLABLE_NUMBER,
    premium_frequency: NULLABLE_STRING
  }.freeze

  schema({
    type: "object",
    properties: {
      document_type: { type: %w[string null], enum: Import::DOCUMENT_TYPES + [ nil ] },
      summary: { type: %w[string null] },
      extracted_data: {
        type: %w[object null],
        properties: {
          institution_name: NULLABLE_STRING, statement_period_start: NULLABLE_STRING, statement_period_end: NULLABLE_STRING,
          transaction_count: { type: %w[integer null] }, opening_balance: NULLABLE_NUMBER, closing_balance: NULLABLE_NUMBER,
          currency: NULLABLE_STRING, account_holder: NULLABLE_STRING,
          contract: { type: %w[object null], properties: CONTRACT_FIELDS, required: CONTRACT_FIELDS.keys.map(&:to_s),
                      additionalProperties: false }
        },
        required: %w[institution_name statement_period_start statement_period_end transaction_count opening_balance
                     closing_balance currency account_holder contract],
        additionalProperties: false
      }
    },
    required: %w[document_type summary extracted_data],
    additionalProperties: false
  }.freeze)

  # A statement page answered after a cover page is the answer to keep: splitting a batch can
  # classify both, and by then there is no retry left. No answer at all (no slice fitted) is
  # unusable, so Auto reads another way rather than classify the file as nothing.
  def merge_values(values)
    values.find { Ai::PdfReading::STATEMENT_TYPES.include?(_1[:document_type].to_s) } || values.first ||
      raise(Ai::Error::InvalidOutput, "no batch of the document was answered")
  end
end
