class AccountShare < ApplicationRecord
  belongs_to :account
  belongs_to :user

  PERMISSIONS = %w[full_control read_write read_only].freeze
  # Share tiers that may annotate (category, tags, notes, merchant); owners
  # always can. Single source for the per-account check and bulk scopes.
  ANNOTATE_PERMISSIONS = %w[full_control read_write].freeze
  # Fields those annotate-only tiers may change: notes on the entry, and
  # category, merchant and tags on its transaction. Single-entry edits and
  # bulk edits both filter through these lists.
  ANNOTATE_ENTRY_ATTRIBUTES = %i[notes].freeze
  ANNOTATE_TRANSACTION_ATTRIBUTES = %i[category_id merchant_id tag_ids].freeze

  validates :permission, inclusion: { in: PERMISSIONS }
  validates :user_id, uniqueness: { scope: :account_id }
  validate :cannot_share_with_owner
  validate :user_in_same_family

  # A receipt suggestion on this account needs its uploader to keep write access.
  # One declaration: Rails keeps only the last of several commit callbacks
  # naming the same method.
  after_commit :release_receipt_suggestions, on: %i[update destroy], if: -> { destroyed? || saved_change_to_permission? }

  scope :with_permission, ->(permission) { where(permission: permission) }

  # Cache-key fragment for data scoped to the accounts shared with a user.
  # Digests every share row, so a revoked or replaced share and a second
  # change within the same second all change it, unlike count/max(updated_at).
  def self.cache_version_for(user)
    rows = where(user: user).order(:account_id)
      .pluck(:account_id, :permission, :include_in_finances, :updated_at)
    Digest::SHA256.hexdigest(rows.map { |row| row.map { |v| v.is_a?(Time) ? v.to_f : v } }.to_json)
  end

  def full_control?
    permission == "full_control"
  end

  def read_write?
    permission == "read_write"
  end

  def read_only?
    permission == "read_only"
  end

  def can_annotate?
    permission.in?(ANNOTATE_PERMISSIONS)
  end

  def can_edit?
    full_control?
  end

  private
    def release_receipt_suggestions
      # Gone with its account (e.g. a family data reset): nothing to release.
      return if account.nil? || account.destroyed?

      Receipt.release_unwritable_suggestions(account)
    end

    def cannot_share_with_owner
      if account && user && account.owner_id == user_id
        errors.add(:user, "is already the owner of this account")
      end
    end

    def user_in_same_family
      if account && user && user.family_id != account.family_id
        errors.add(:user, "must be in the same family")
      end
    end
end
