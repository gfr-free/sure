# carried_forward: the importer filled this date by repeating an earlier
# price; a real quote is carried_forward: false. provisional: a recent
# carried-forward price the importer asks the provider for again. Every
# provisional row is carried forward (provisional rows stored before the
# column existed were backfilled), so readers of real quotes filter on
# carried_forward alone.
class Security::Price < ApplicationRecord
  belongs_to :security

  # price is numeric(19,4). The sign rule is also a database check constraint,
  # since prices are bulk-written with upsert_all.
  MAX_PRICE = BigDecimal("1e15")

  validates :date, :price, :currency, presence: true
  validates :price, numericality: { greater_than_or_equal_to: 0, less_than: MAX_PRICE }, allow_nil: true
  validates :date, uniqueness: { scope: %i[security_id currency] }
end
