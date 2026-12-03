# The sidebar sparkline of one account group, over the accounts the current user sees there.
class AccountableSparkline
  IDENTITY_COLUMNS = [ :id, :plaid_account_id, :simplefin_account_id, Arel.sql("account_providers.id") ].freeze

  # #version of several groups, reading their account rows in one query.
  # Pass the sidebar's per-account sparkline versions to reuse them.
  def self.versions(accountables, account_versions: nil)
    rows = scope.where(accountable_type: accountables.map(&:name))
      .left_outer_joins(:account_providers)
      .pluck(:accountable_type, :currency, *IDENTITY_COLUMNS)
    rate_versions = exchange_rate_versions(rows.map(&:second))
    account_versions ||= account_versions_for(rows.map(&:third))
    grouped = rows.group_by(&:first)

    accountables.to_h do |accountable|
      group_rows = grouped.fetch(accountable.name, [])
      sparkline = new(
        accountable,
        account_identity_rows: group_rows.map { |row| row.drop(2) },
        currencies: group_rows.map(&:second),
        account_versions: account_versions,
        rate_versions: rate_versions
      )
      [ accountable, sparkline.version ]
    end
  end

  # { currency => version } of the rates that convert it into the family
  # currency over the sparkline's window. Rates fetched later in the day move
  # the converted points, so they are part of the group's version.
  def self.exchange_rate_versions(currencies)
    target = Current.family.currency
    foreign = currencies.uniq - [ target ]
    return {} if foreign.empty?

    ExchangeRate.where(from_currency: foreign, to_currency: target, date: (Period.last_30_days.start_date - 7.days)..)
      .group(:from_currency)
      .pluck(:from_currency, Arel.sql("count(*)"), Arel.sql("max(updated_at)"))
      .to_h { |currency, count, max_at| [ currency, "#{count}-#{max_at&.to_f}" ] }
  end

  def self.account_versions_for(account_ids)
    return {} if account_ids.empty?

    # Only the columns the versions read, not whole account records.
    Account.sparkline_versions(Account.where(id: account_ids.uniq).select(:id, :accountable_type, :updated_at).to_a)
  end

  # Same accounts the sidebar group total sums: accessible to the current
  # user, visible, included in reports and counted in their finances (owned,
  # or shared with include_in_finances).
  def self.scope
    Current.accessible_accounts.visible.included_in_reports.included_in_finances_for(Current.user)
  end

  def initialize(accountable, account_identity_rows: nil, currencies: nil, account_versions: nil, rate_versions: nil)
    @accountable = accountable
    @account_identity_rows = account_identity_rows
    @currencies = currencies
    @account_versions = account_versions
    @rate_versions = rate_versions
  end

  def series
    Rails.cache.fetch(cache_key, expires_in: 24.hours) { build_series }
  end

  # Changes whenever the sparkline does; the sidebar puts it in the frame URL.
  def version
    Digest::SHA256.hexdigest("#{cache_key}_#{I18n.locale}").first(16)
  end

  # The series is built from exactly these account rows, so the key carries a
  # digest of them. A share count/timestamp version can stay the same while
  # the counted set changes (ownership moved by update_all, shares replaced
  # with older timestamps, report exclusion toggled); the row digest changes
  # whenever the set does and never repeats for a different set.
  #
  # The data part comes from the group's own accounts (their sparkline
  # versions) and the exchange rates that convert them, so a sync of an
  # account in another group leaves this key alone.
  def cache_key
    @cache_key ||= [
      family.id,
      family.currency,
      "#{@accountable.name}_sparkline",
      Account::Chartable::SPARKLINE_CACHE_VERSION,
      Date.current,
      account_rows_digest,
      data_digest
    ].join("_")
  end

  private
    def family
      @family ||= Current.family
    end

    def account_scope
      @account_scope ||= self.class.scope.where(accountable_type: @accountable.name)
    end

    def account_ids
      @account_ids ||= account_identity_rows.map(&:first).uniq
    end

    def account_identity_rows
      @account_identity_rows ||= account_scope
        .left_outer_joins(:account_providers)
        .pluck(*IDENTITY_COLUMNS)
    end

    def build_series
      return aggregate_normalized_series if requires_normalized_aggregation?

      Balance::ChartSeriesBuilder.new(
        account_ids: account_ids,
        currency: family.currency,
        period: Period.last_30_days,
        favorable_direction: @accountable.favorable_direction,
        interval: "1 day"
      ).balance_series
    end

    # balance_type is derived purely from accountable_type, so only Investment/Crypto
    # can yield :investment. Short-circuit to avoid an N+1 `account.linked?` check
    # on every account for non-investment accountable types (loan, credit_card, etc).
    # The `Account.linked` scope is the SQL-level mirror of `Account#linked?`.
    def requires_normalized_aggregation?
      return false unless %w[Investment Crypto].include?(@accountable.name)

      account_identity_rows.any? do |_account_id, plaid_account_id, simplefin_account_id, account_provider_id|
        plaid_account_id.present? || simplefin_account_id.present? || account_provider_id.present?
      end
    end

    def aggregate_normalized_series
      Balance::LinkedInvestmentSeriesNormalizer.aggregate_account_ids(
        account_ids: account_ids,
        currency: family.currency,
        period: Period.last_30_days,
        favorable_direction: @accountable.favorable_direction,
        interval: "1 day"
      )
    end

    def data_digest
      account_versions = @account_versions || {}
      missing = account_ids - account_versions.keys
      account_versions = account_versions.merge(self.class.account_versions_for(missing)) if missing.any?
      rate_versions = @rate_versions || self.class.exchange_rate_versions(currencies)
      parts = account_ids.sort.map { |id| [ id, account_versions[id] ] } +
        currencies.uniq.sort.map { |currency| [ currency, rate_versions[currency] ] }
      Digest::SHA256.hexdigest(parts.to_json)
    end

    def currencies
      @currencies ||= account_scope.distinct.pluck(:currency)
    end

    def account_rows_digest
      Digest::SHA256.hexdigest(account_identity_rows.map { |row| row.join(":") }.sort.join(","))
    end
end
