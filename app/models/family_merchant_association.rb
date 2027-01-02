class FamilyMerchantAssociation < ApplicationRecord
  MERGE_LOCK_NAMESPACE = 4016

  belongs_to :family
  belongs_to :merchant
  # Set when merchant enhancement merged this provider merchant into another
  # one for this family. Provider syncs read it so the merge survives them.
  belongs_to :merged_into, class_name: "Merchant", optional: true

  scope :recently_unlinked, -> { where(unlinked_at: 30.days.ago..).where.not(unlinked_at: nil) }
  scope :unlinks, -> { where(merged_into_id: nil) }

  # The merchant the family's transactions use in place of this one: the
  # merge target for a provider merchant merged away, otherwise itself.
  def self.resolve_merge(family, merchant)
    return merchant unless merchant.is_a?(ProviderMerchant)

    target_id = where(family: family, merchant: merchant).where.not(merged_into_id: nil).pick(:merged_into_id)
    (target_id && Merchant.find_by(id: target_id)) || merchant
  end

  # Serializes merges within one family until the surrounding transaction
  # ends, so parallel enhancement batches can't merge in opposite directions.
  def self.lock_merges!(family)
    connection.execute(sanitize_sql_array([ "SELECT pg_advisory_xact_lock(?, hashtext(?))", MERGE_LOCK_NAMESPACE, family.id.to_s ]))
  end

  # Records, for one family, that the duplicates now belong to target, and
  # moves earlier merges into a duplicate on to target, so a lookup never
  # needs more than one step.
  def self.record_merge!(family, duplicates:, target:)
    duplicate_ids = Array(duplicates).map(&:id)
    return if duplicate_ids.empty?

    where(family: family, merged_into_id: duplicate_ids).update_all(merged_into_id: target.id, updated_at: Time.current)
    where(family: family, merchant: target).where.not(merged_into_id: nil).update_all(merged_into_id: nil, updated_at: Time.current)

    # An upsert: the family may already have an unlink row for a duplicate.
    upsert_all(
      duplicate_ids.map { |id| { family_id: family.id, merchant_id: id, merged_into_id: target.id, unlinked_at: nil } },
      unique_by: [ :family_id, :merchant_id ]
    )
  end
end
