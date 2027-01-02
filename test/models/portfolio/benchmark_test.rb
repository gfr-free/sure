require "test_helper"

class Portfolio::BenchmarkTest < ActiveSupport::TestCase
  setup do
    @security = Security.create!(ticker: "BMRK", name: "World Index ETF", exchange_operating_mic: "XAMS")
    @dates = [ Date.new(2026, 3, 2), Date.new(2026, 3, 3), Date.new(2026, 3, 4) ]
  end

  test "rebases the price on 100 at the day before the first date" do
    price "2026-03-01", 50
    price "2026-03-02", 51
    price "2026-03-03", 49.5
    price "2026-03-04", 55

    benchmark = build(currency: "USD")

    assert_equal :ok, benchmark.status
    assert_equal [ Date.new(2026, 3, 1), *@dates ], benchmark.index_series.map(&:first)
    assert_equal [ 100, 102, 99, 110 ], benchmark.index_series.map { |_date, level| level.to_f }
    assert_in_delta 0.10, benchmark.period_return, 1e-9
  end

  # A weekend or holiday leaves no price; the last earlier one stands in.
  test "carries the last price over days without one" do
    price "2026-02-27", 40 # the Friday before a base day on a Sunday
    price "2026-03-03", 44

    series = build(currency: "USD").index_series

    assert_equal [ 100, 100, 110, 110 ], series.map { |_date, level| level.to_f }
  end

  test "converts the prices into the portfolio's currency before rebasing" do
    price "2026-03-01", 100, currency: "EUR"
    price "2026-03-04", 100, currency: "EUR"
    rate "2026-03-01", 1.0
    rate "2026-03-04", 1.1

    benchmark = build(currency: "USD")

    assert_equal :ok, benchmark.status
    # The price did not move; the euro gained 10%, and a dollar investor in
    # the fund gained with it.
    assert_in_delta 110, benchmark.index_series.last.last.to_f, 1e-9
  end

  test "reports a missing exchange rate instead of drawing at 1:1" do
    price "2026-03-01", 100, currency: "EUR"
    price "2026-03-04", 110, currency: "EUR"

    benchmark = build(currency: "USD")

    assert_equal :rate_missing, benchmark.status
    assert_empty benchmark.index_series
    assert_nil benchmark.period_return
  end

  test "reports a security with no prices at all" do
    assert_equal :no_prices, build(currency: "USD").status
  end

  # A history that begins inside the period has no base to rebase on.
  test "reports a history that starts after the base day" do
    price "2026-03-03", 50
    price "2026-03-04", 55

    assert_equal :start_missing, build(currency: "USD").status
  end

  # Prices older than the carry are history that is missing, not a weekend.
  test "does not carry a price from further back than the carry window" do
    price "2026-02-01", 50
    price "2026-03-04", 55

    assert_equal :start_missing, build(currency: "USD").status
  end

  test "a caret ticker is a price index without dividends" do
    assert_not build(currency: "USD").price_index?
    assert Portfolio::Benchmark.new(security: Security.new(ticker: "^GSPC"), currency: "USD", dates: @dates).price_index?
  end

  test "the price window reaches back to the family's first investment entry" do
    family = families(:dylan_family)
    first = Entry.joins(:account)
      .where(accounts: { family_id: family.id, accountable_type: InvestmentStatement::HistoricalScope::INVESTMENT_ACCOUNTABLE_TYPES })
      .minimum(:date)
    today = Date.new(2026, 12, 17)

    window = Portfolio::Benchmark.price_window(family, today: today)

    expected_start = [ first, today - MarketDataImporter::SNAPSHOT_DAYS ].compact.min - Portfolio::Benchmark::CARRY_DAYS
    assert_equal expected_start, window.start_date
    assert_equal today, window.end_date
  end

  test "import fetches the benchmark's prices and the rate into the family's currency" do
    family = families(:dylan_family)
    family.benchmarks.create!(security: @security, primary: true)
    today = Date.new(2026, 12, 17)
    window = Portfolio::Benchmark.price_window(family, today: today)

    @security.expects(:import_provider_prices).with(start_date: window.start_date, end_date: today).returns([ 1, nil ])
    family.stubs(:benchmark_security).returns(@security)
    price "2026-12-16", 80, currency: "EUR"
    ExchangeRate.stubs(:configured_provider).returns(mock("provider"))
    ExchangeRate.expects(:import_provider_rates).with(from: "EUR", to: "USD", start_date: window.start_date, end_date: today)

    Portfolio::Benchmark.import_prices!(family, today: today)
  end

  test "import skips an offline security" do
    family = families(:dylan_family)
    @security.update!(offline: true)
    family.benchmarks.create!(security: @security, primary: true)
    Security.any_instance.expects(:import_provider_prices).never

    Portfolio::Benchmark.import_prices!(family)
  end

  private
    def build(currency:)
      Portfolio::Benchmark.new(security: @security, currency: currency, dates: @dates)
    end

    def price(date, value, currency: "USD")
      Security::Price.create!(security: @security, date: Date.parse(date), price: value, currency: currency)
    end

    def rate(date, value)
      ExchangeRate.create!(from_currency: "EUR", to_currency: "USD", date: Date.parse(date), rate: value)
    end
end
