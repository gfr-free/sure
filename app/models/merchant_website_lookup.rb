# Outcome of the last LLM website lookup for a provider merchant, per family.
#
# ProviderMerchants are shared by every family on the instance, but the LLM is
# asked on behalf of one family, with that family's model and consent. A miss
# is therefore remembered only for the family that asked: a weak model in one
# family must not hold the merchant back for everyone else.
#
#   found     - the LLM returned a website
#   not_found - the LLM explicitly answered that it knows no website
#   failed    - the answer left this merchant out, or its website could not be saved
class MerchantWebsiteLookup < ApplicationRecord
  belongs_to :family
  belongs_to :merchant

  enum :status, { found: "found", not_found: "not_found", failed: "failed" }, validate: true

  # Stores one status for many merchants of a family in a single query.
  def self.record!(family:, merchant_ids:, status:)
    return if merchant_ids.empty?

    # A merchant deleted while the LLM call ran would fail the foreign key.
    merchant_ids = Merchant.where(id: merchant_ids.uniq).pluck(:id)
    return if merchant_ids.empty?

    now = Time.current
    rows = merchant_ids.map do |merchant_id|
      { family_id: family.id, merchant_id: merchant_id, status: statuses.fetch(status.to_s), attempted_at: now }
    end

    upsert_all(rows, unique_by: %i[family_id merchant_id], update_only: %i[status attempted_at])
  end
end
