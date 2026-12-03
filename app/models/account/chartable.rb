module Account::Chartable
  extend ActiveSupport::Concern
  SPARKLINE_CACHE_VERSION = "v4-#{ExchangeRate::CONVERSION_CACHE_VERSION}"

  def favorable_direction
    classification == "asset" ? "up" : "down"
  end

  # Returns the chart Series for this account over the given period.
  # Supported views: :balance, :cash_balance, :holdings_balance, :gains.
  def balance_series(period: Period.last_30_days, view: :balance, interval: nil)
    raise ArgumentError, "Invalid view type" unless [ :balance, :cash_balance, :holdings_balance, :gains ].include?(view.to_sym)

    @balance_series ||= {}

    memo_key = [ period.start_date, period.end_date, interval ].compact.join("_")

    builder = (@balance_series[memo_key] ||= Balance::ChartSeriesBuilder.new(
      account_ids: [ id ],
      currency: self.currency,
      period: period,
      favorable_direction: favorable_direction,
      interval: interval
    ))

    normalize_linked_investment_series(builder.send("#{view}_series"), view: view)
  end

  def sparkline_series
    Rails.cache.fetch(sparkline_cache_key, expires_in: 24.hours) do
      balance_series
    end
  end

  # Built from this account's own data, so a sync of another account keeps it cached.
  # Investment series are also normalized from this account's entries and holdings
  # (Balance::LinkedInvestmentSeriesNormalizer), so their versions join the key.
  def sparkline_cache_key
    @sparkline_cache_key ||= sparkline_cache_key_from(
      balances_version: self.class.rows_version(balances.pick(*self.class.rows_version_columns(Balance))),
      providers_version: self.class.rows_version(account_providers.pick(*self.class.rows_version_columns(AccountProvider))),
      last_synced_at: last_synced_at,
      investment_version: (investment_sparkline_version if balance_type == :investment)
    )
  end

  def sparkline_cache_key_from(balances_version:, providers_version:, last_synced_at:, investment_version: nil)
    [
      "account_sparkline", SPARKLINE_CACHE_VERSION, id, updated_at.to_f, last_synced_at&.to_f,
      balances_version, providers_version, Date.current, investment_version
    ].compact.join("_")
  end

  # Changes whenever the sparkline does; the sidebar puts it in the frame URL.
  def sparkline_version
    self.class.sparkline_version_for(sparkline_cache_key)
  end

  class_methods do
    # #sparkline_version of many accounts from two queries instead of three or more per account.
    def sparkline_versions(accounts)
      ids = accounts.map(&:id)
      investment_ids = accounts.select { |account| account.balance_type == :investment }.map(&:id)
      versions = grouped_rows_versions(
        balances: [ Balance, ids ], providers: [ AccountProvider, ids ],
        entries: [ Entry, investment_ids ], holdings: [ Holding, investment_ids ]
      )
      synced = Sync.latest_completed_by_syncable(accounts)
      empty = rows_version([ 0, nil ])

      accounts.to_h do |account|
        investment_version = if account.balance_type == :investment
          [ versions[:entries].fetch(account.id, empty), versions[:holdings].fetch(account.id, empty) ].join("_")
        end
        key = account.sparkline_cache_key_from(
          balances_version: versions[:balances].fetch(account.id, empty),
          providers_version: versions[:providers].fetch(account.id, empty),
          last_synced_at: synced[[ account.class.base_class.name, account.id ]]&.completed_at,
          investment_version: investment_version
        )
        [ account.id, sparkline_version_for(key) ]
      end
    end

    def sparkline_version_for(cache_key)
      Digest::SHA256.hexdigest("#{cache_key}_#{I18n.locale}").first(16)
    end

    def rows_version_columns(model)
      [ Arel.sql("count(*)"), Arel.sql("max(#{model.table_name}.updated_at)") ]
    end

    def rows_version(count_and_max_updated_at)
      count_and_max_updated_at.map { |v| v&.to_f }.join("-")
    end

    # { part => { account_id => rows_version } } for each part's model and
    # account ids, from one UNION ALL query.
    def grouped_rows_versions(parts)
      selects = parts.filter_map do |part, (model, account_ids)|
        next if account_ids.empty?

        model.where(account_id: account_ids).group(:account_id)
          .select(Arel.sql("#{connection.quote(part.to_s)} AS part"), :account_id, *rows_version_columns(model)).to_sql
      end
      versions = parts.keys.index_with { {} }
      return versions if selects.empty?

      connection.select_all(selects.map { |sql| "(#{sql})" }.join(" UNION ALL ")).cast_values.each do |part, account_id, *version|
        versions[part.to_sym][account_id] = rows_version(version)
      end
      versions
    end
  end

  private
    def investment_sparkline_version
      [
        self.class.rows_version(entries.pick(*self.class.rows_version_columns(Entry))),
        self.class.rows_version(holdings.pick(*self.class.rows_version_columns(Holding)))
      ].join("_")
    end

    def normalize_linked_investment_series(series, view: :balance)
      Balance::LinkedInvestmentSeriesNormalizer.new(account: self, series: series, view: view).normalize
    end
end
