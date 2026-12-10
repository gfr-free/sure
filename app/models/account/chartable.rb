module Account::Chartable
  extend ActiveSupport::Concern
  SPARKLINE_CACHE_VERSION = "v4-#{ExchangeRate::CONVERSION_CACHE_VERSION}"

  def favorable_direction
    classification == "asset" ? "up" : "down"
  end

  # Returns the chart Series for this account over the given period.
  # Supported views: :balance, :cash_balance, :holdings_balance, :gains,
  # :net_contributions.
  # The net contributions line reads Portfolio::DailyReturns, which covers
  # accounts that hold trades only; any other account draws its balance.
  #
  # `value_series` is for :net_contributions: the Total value series the
  # caller already built for the same period and interval, so it is not
  # built again.
  def balance_series(period: Period.last_30_days, view: :balance, interval: nil, value_series: nil)
    raise ArgumentError, "Invalid view type" unless [ :balance, :cash_balance, :holdings_balance, :gains, :net_contributions ].include?(view.to_sym)
    if view.to_sym == :net_contributions
      return net_contributions_series(period: period, interval: interval, value_series: value_series) if supports_trades?

      view = :balance
    end

    builder = chart_series_builder(period: period, interval: interval)

    normalize_linked_investment_series(builder.send("#{view}_series"), view: view)
  end

  # True when a flow the net contributions line counts could not be valued,
  # so the chart can say the line is incomplete.
  # `value_dates` are the Total value line's dates, when the caller has them.
  def net_contributions_incomplete?(period: Period.last_30_days, interval: nil, value_dates: nil)
    return false unless supports_trades?

    value_dates ||= balance_series(period: period, view: :balance, interval: interval).values.map(&:date)

    chart_series_builder(period: period, interval: interval)
      .net_contributions_incomplete?(anchor_date: net_contributions_anchor_date, dates: value_dates)
  end

  # False when the Total value line over `value_dates` kept points from
  # before a linked investment account's supported history starts. The
  # normalizer trims the line to that start only when some point is on or
  # after it, while net contributions always count from it, so there is no
  # line to set beside those points.
  def net_contributions_comparable?(value_dates:)
    anchor_date = net_contributions_anchor_date
    anchor_date.nil? || value_dates.none? { |date| date < anchor_date }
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

    # One builder per period and interval, so the views of one chart share its
    # memoized balance query.
    def chart_series_builder(period:, interval:)
      @balance_series ||= {}

      memo_key = [ period.start_date, period.end_date, interval ].compact.join("_")

      @balance_series[memo_key] ||= Balance::ChartSeriesBuilder.new(
        account_ids: [ id ],
        currency: self.currency,
        period: period,
        favorable_direction: favorable_direction,
        interval: interval
      )
    end

    # Net contributions on the same dates as the Total value line.
    #
    # The normalizer does not run on this series: it would prepend a
    # synthetic opening point of its own. Instead the line is sampled on the
    # value line's dates, after that line's trim. For a linked investment
    # account whose value line is trimmed to supported history, the line
    # starts from the balance held before the trim day's activity and counts
    # that day's flows, so the gap between the lines is the market's
    # from the trim date on. The anchor comes from the account's history,
    # not the period, so it is the same whichever period is shown.
    #
    # On the anchor date the line is measured at the same moment as the
    # value line's own point there. That point is the day's close when the
    # balance query sampled it unchanged, and the balance before the day's
    # activity when the normalizer supplied it instead (a coarse interval's
    # prepended opening, or its reset of the first point).
    def net_contributions_series(period:, interval:, value_series: nil)
      builder = chart_series_builder(period: period, interval: interval)
      value_series ||= balance_series(period: period, view: :balance, interval: interval)
      value_dates = value_series.values.map(&:date)
      anchor_date = net_contributions_anchor_date
      before_activity = value_point_before_activity?(value_series, builder: builder, date: anchor_date)
      series = builder.net_contributions_series(
        anchor_date: anchor_date,
        dates: value_dates,
        anchor_before_activity: before_activity,
        anchor_opening: (value_series.values.find { |value| value.date == anchor_date }&.value&.amount if before_activity)
      )

      Series.new(
        start_date: value_dates.min || series.start_date,
        end_date: series.end_date,
        interval: series.interval,
        values: series.values,
        favorable_direction: series.favorable_direction
      )
    end

    # True when the value line's point on `date` was supplied by the
    # normalizer as the balance before the day's activity: prepended on a
    # date the balance query never sampled (a coarse interval), or a sampled
    # point reset on the first provider activity date. The
    # normalizer's rule decides, not the point's value, since a reset point
    # can equal the day's close (a flow offset by the market). False when
    # there is no such point.
    def value_point_before_activity?(value_series, builder:, date:)
      return false unless date && value_series.values.any? { |value| value.date == date }

      builder.balance_series.values.none? { |value| value.date == date } ||
        supported_history.resets_point_on?(date)
    end

    def net_contributions_anchor_date
      return unless linked? && balance_type == :investment

      supported_history.supported_history_start_date
    end

    # One per account, so a chart's comparison checks and its line share the
    # anchor's entries and holdings reads. Account#reload drops it.
    def supported_history
      @supported_history ||= Balance::LinkedInvestmentSeriesNormalizer.new(account: self, series: nil)
    end

    def normalize_linked_investment_series(series, view: :balance)
      Balance::LinkedInvestmentSeriesNormalizer.new(account: self, series: series, view: view).normalize
    end
end
