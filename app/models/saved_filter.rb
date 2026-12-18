# A transaction search a user named and kept, so it can be applied again on
# the transactions page and on the account, merchant and Reports pages that
# share its filter menu. Saved filters belong to one user, not the family: members can
# see different accounts, so a filter naming an account means something
# different for each of them.
class SavedFilter < ApplicationRecord
  MAX_PER_USER = 25
  MAX_FILTERS_BYTES = 10_000

  RELATIVE_DATE_RANGES = %w[current_month last_month last_30_days last_90_days current_year].freeze
  DATE_RANGES = (%w[none fixed] + RELATIVE_DATE_RANGES).freeze

  SCALAR_KEYS = %w[search amount amount_operator start_date end_date active_accounts_only].freeze
  ARRAY_KEYS = %w[accounts account_ids categories merchants types tags status ai_status attachment_status reconcile_status].freeze

  # account_ids and active_accounts_only come from drill-down links (dashboard,
  # insights) and have no control in the filter menu, but they scope the search,
  # so a saved drill-down keeps them.
  #
  # The filters each page's search accepts. Others are left out when a saved
  # filter is applied there (the account page is one account; the merchant
  # page is one merchant).
  PAGE_SCALAR_KEYS = %w[search amount amount_operator start_date end_date].freeze
  PAGE_KEYS = {
    transactions: SCALAR_KEYS + ARRAY_KEYS,
    account: PAGE_SCALAR_KEYS + %w[categories merchants types tags status reconcile_status],
    merchant: PAGE_SCALAR_KEYS + %w[accounts categories tags types status],
    reports: Reports::Filter::KEYS + %w[start_date end_date]
  }.freeze

  belongs_to :user

  scope :alphabetically, -> { order(Arel.sql("lower(name)")) }

  before_validation :normalize_filters

  validates :name, presence: true, length: { maximum: 100 },
    uniqueness: { scope: :user_id, case_sensitive: false }
  validates :date_range, inclusion: { in: DATE_RANGES }
  validate :filters_present
  validate :filters_size
  validate :within_limit, on: :create

  class << self
    # The savable part of a search's q params: only known keys, string
    # values, blanks dropped.
    def filters_from(params)
      hash = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
      hash = hash.stringify_keys

      filters = {}
      SCALAR_KEYS.each do |key|
        value = hash[key]
        filters[key] = value.to_s.strip if value.is_a?(String) || value.is_a?(Numeric)
      end
      ARRAY_KEYS.each do |key|
        values = Array(hash[key]).select { |value| value.is_a?(String) }.map(&:strip)
        filters[key] = values.compact_blank.uniq
      end

      filters = filters.compact_blank
      filters.delete("amount_operator") unless filters["amount"].present?
      filters
    end
  end

  def relative_date_range?
    date_range.in?(RELATIVE_DATE_RANGES)
  end

  # The search to run now: relative ranges resolve against today.
  def query
    return filters.dup unless relative_date_range?

    period = Period.from_key(date_range)
    filters.merge("start_date" => period.start_date.iso8601, "end_date" => period.end_date.iso8601)
  end

  # The search for one page, and the filter keys that page can't apply.
  def query_for(page, exclude: [])
    full = query
    allowed = PAGE_KEYS.fetch(page) - exclude
    applied = full.slice(*allowed)
    [ applied, full.keys - applied.keys ]
  end

  private
    def normalize_filters
      self.filters = self.class.filters_from(filters || {})
      self.date_range = "none" if date_range == "fixed" && filters.values_at("start_date", "end_date").all?(&:blank?)
      self.filters = filters.except("start_date", "end_date") unless date_range == "fixed"
    end

    def filters_present
      return if filters.present? || relative_date_range?

      errors.add(:filters, :blank)
    end

    def filters_size
      errors.add(:filters, :too_long) if filters.to_json.bytesize > MAX_FILTERS_BYTES
    end

    def within_limit
      return unless user && user.saved_filters.count >= MAX_PER_USER

      errors.add(:base, :limit_reached, count: MAX_PER_USER)
    end
end
