# The Reports page's filter, in the transactions page's terms: account,
# category, merchant and tag names as the shared filter menu submits them in
# `q`, plus account ids from drill-down links and saved filters.
#
# The parameters Reports used before the shared menu (`filter_tag_ids[]`,
# `filter_account_id`, `filter_category_id`) are still read, so bookmarks and
# Google Sheets export URLs keep working; they are turned into the same
# names, and links the page draws carry only `q`.
class Reports::Filter
  KEYS = %w[accounts account_ids categories merchants tags].freeze
  # The filters that select transactions rather than accounts. Balance-based
  # sections (net worth, investments) can't apply them.
  TRANSACTION_KEYS = %w[categories merchants tags].freeze

  attr_reader :family, :user, :values

  def self.from_params(params, family:, user:)
    q = params[:q]
    q = q.respond_to?(:to_unsafe_h) ? q.to_unsafe_h : {} unless q.is_a?(Hash)
    q = q.stringify_keys

    values = KEYS.index_with { |key| strings(q[key]) }

    legacy_tag_ids = strings(params[:filter_tag_ids])
    values["tags"] |= family.tags.where(id: legacy_tag_ids).pluck(:name) if legacy_tag_ids.any?

    legacy_account_id = strings(params[:filter_account_id])
    values["account_ids"] |= legacy_account_id

    legacy_category_id = strings(params[:filter_category_id])
    values["categories"] |= family.categories.where(id: legacy_category_id).pluck(:name) if legacy_category_id.any?

    new(family: family, user: user, values: values)
  end

  def self.strings(value)
    Array(value).select { |item| item.is_a?(String) }.map(&:strip).compact_blank.uniq
  end
  private_class_method :strings

  def initialize(family:, user:, values: {})
    @family = family
    @user = user
    @values = KEYS.index_with { |key| Array(values[key]).map(&:to_s).compact_blank.uniq.sort }.compact_blank.freeze
  end

  def any?
    values.any?
  end

  def accounts?
    values.key?("accounts") || values.key?("account_ids")
  end

  # Whether a filter narrows transactions in a way balances can't follow.
  def transaction_filters?
    values.slice(*TRANSACTION_KEYS).any?
  end

  # The `q` hash for links back to the report and for saving the filter.
  def to_params
    values.transform_values(&:dup)
  end

  # Narrows a Transaction relation that has entries and accounts joined, as
  # the transactions page's search narrows it.
  def apply(scope)
    scope = EntrySearch.apply_accounts_filter(scope, values["accounts"], values["account_ids"])
    scope = Transaction::Search.apply_category_filter(scope, values["categories"], family)
    scope = Transaction::Search.apply_merchant_filter(scope, values["merchants"])
    Transaction::Search.apply_tag_filter(scope, values["tags"])
  end

  # Trades carry no category, merchant or tag the menu offers, so those
  # filters leave them out; an account filter keeps the trades of those accounts.
  def apply_to_trades(scope)
    return scope.none if transaction_filters?

    scope = scope.where(accounts: { name: values["accounts"] }) if values.key?("accounts")
    scope = scope.where(accounts: { id: values["account_ids"] }) if values.key?("account_ids")
    scope
  end

  # The ids of the member's accounts the account filter names, for sections
  # built from balances. Nil when there is no account filter.
  def account_ids
    return unless accounts?

    @account_ids ||= begin
      scope = user.accessible_accounts
      scope = scope.where(name: values["accounts"]) if values.key?("accounts")
      scope = scope.where(id: values["account_ids"]) if values.key?("account_ids")
      scope.pluck(:id)
    end
  end

  def cache_key
    Digest::SHA256.hexdigest(values.to_json)
  end

  # Filters match by name, and a rename changes what a name matches without
  # touching any entry, so cached figures for a filter also depend on when the
  # filtered records last changed.
  def freshness_key
    @freshness_key ||= [
      (family.accounts.maximum(:updated_at)&.to_f if accounts?),
      (family.categories.maximum(:updated_at)&.to_f if values.key?("categories")),
      (Merchant.where(id: family.transactions.select(:merchant_id)).maximum(:updated_at)&.to_f if values.key?("merchants"))
    ]
  end
end
