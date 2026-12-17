# A market index the portfolio's return is compared against, drawn as a
# second line on the portfolio's index chart.
#
# The benchmark is any security the family picked (Family#benchmark_security),
# usually an accumulating ETF that tracks an index: its price includes the
# dividends the portfolio's return includes too, where a price index such as
# ^GSPC leaves them out.
#
# Both lines are rebased on 100 on the same base day, the day before the
# portfolio index's first level, and the benchmark's prices are converted to the
# portfolio's currency first, so the gap between the lines at any date is the
# difference of the two returns in percentage points.
class Portfolio::Benchmark
  # A weekend, a holiday or a provider that skipped a day leaves no price for
  # the date; the last earlier price stands in, from at most this many days
  # back. A longer gap means the history is missing, not a market closure.
  CARRY_DAYS = 7

  # Securities whose return leaves out distributions. Price indices carry a
  # caret in the tickers every provider that lists them uses.
  PRICE_INDEX_PREFIX = "^".freeze

  # :ok             both lines are drawn
  # :no_prices      the security has no stored price at all (none imported yet,
  #                 or the provider does not list it)
  # :start_missing  no price on or shortly before the period's base day
  # :rate_missing   no exchange rate from the price's currency to `currency`
  attr_reader :security, :currency

  def initialize(security:, currency:, dates:)
    @security = security
    @currency = currency
    @dates = dates
  end

  def status
    compute[:status]
  end

  def ok?
    status == :ok
  end

  # [[date, level], ...] for the base day and every date of the portfolio's
  # index, rebased on 100 at the base day. Empty unless #ok?.
  def index_series
    compute[:series]
  end

  # The benchmark's return over the period, as a fraction. nil unless #ok?.
  def period_return
    return nil unless ok? && index_series.any?

    index_series.last.last / 100 - 1
  end

  def price_index?
    security.ticker.to_s.start_with?(PRICE_INDEX_PREFIX)
  end

  # The window of prices a family's benchmark needs: from the first investment
  # entry (or a month back, for a family with none yet), less the carry, to
  # `today`. The market data importer fetches it although nobody holds the
  # security.
  def self.price_window(family, today:)
    first_entry = Entry.joins(:account)
      .where(accounts: { family_id: family.id, accountable_type: InvestmentStatement::HistoricalScope::INVESTMENT_ACCOUNTABLE_TYPES })
      .minimum(:date)
    start = [ first_entry, today - MarketDataImporter::SNAPSHOT_DAYS ].compact.min - CARRY_DAYS

    Security::Price::ImportWindows::Window.new(start_date: start, end_date: today)
  end

  # Fetches the benchmark's prices for the family's window, then the rate from
  # their currency to the family's. Run when the family picks a benchmark, so
  # the line can be drawn before the next daily import.
  def self.import_prices!(family, today: Date.current)
    security = family.benchmark_security
    return if security.nil? || security.offline?

    window = price_window(family, today: today)
    security.import_provider_prices(start_date: window.start_date, end_date: window.end_date)

    price_currency = security.prices.order(date: :desc).pick(:currency)
    target = family.currency
    return if price_currency.blank? || target.blank? || price_currency == target
    # configured_provider, not provider: a misnamed provider in the settings
    # raises there, and the job would fail after fetching the prices.
    return unless ExchangeRate.configured_provider

    ExchangeRate.import_provider_rates(from: price_currency, to: target, start_date: window.start_date, end_date: window.end_date)
  end

  private
    attr_reader :dates

    def compute
      @compute ||= build
    end

    def build
      return result(:start_missing) if dates.empty?

      base_date = dates.first - 1
      price_currency = security.prices.order(date: :desc).pick(:currency)
      return result(:no_prices) if price_currency.nil?

      prices = price_map(price_currency, base_date)
      rates = price_currency == currency ? nil : rate_map(price_currency, base_date)
      return result(:rate_missing) if rates && rates.empty?

      base = converted(prices, rates, base_date)
      return result(base == :rate_missing ? :rate_missing : :start_missing) unless base.is_a?(BigDecimal) && base.positive?

      series = [ [ base_date, BigDecimal(100) ] ]
      last_level = series.first.last
      dates.each do |date|
        value = converted(prices, rates, date)
        # A gap inside the period keeps the last level: the line runs flat
        # rather than breaking or dropping to zero.
        last_level = (value / base * 100) if value.is_a?(BigDecimal)
        series << [ date, last_level ]
      end

      { status: :ok, series: series }
    end

    def result(status)
      { status: status, series: [] }
    end

    # Prices in one currency, by date, from the carry before the base day to
    # the period's end. One query for the whole period.
    def price_map(price_currency, base_date)
      security.prices
        .where(currency: price_currency, date: (base_date - CARRY_DAYS)..dates.last)
        .order(:date)
        .pluck(:date, :price)
        .to_h
    end

    def rate_map(from, base_date)
      ExchangeRate
        .where(from_currency: from, to_currency: currency, date: (base_date - CARRY_DAYS)..dates.last)
        .order(:date)
        .pluck(:date, :rate)
        .to_h
    end

    # The price on `date`, or the last one within CARRY_DAYS before it, in
    # `currency`. nil when there is none, :rate_missing when the price has no
    # rate to convert it by.
    def converted(prices, rates, date)
      price = carried(prices, date)
      return nil if price.nil?
      return BigDecimal(price.to_s) if rates.nil?

      rate = carried(rates, date)
      return :rate_missing if rate.nil?

      BigDecimal(price.to_s) * BigDecimal(rate.to_s)
    end

    def carried(map, date)
      CARRY_DAYS.succ.times do |offset|
        value = map[date - offset]
        return value unless value.nil?
      end
      nil
    end
end
