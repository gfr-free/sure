module SecuritiesTestHelper
  def create_security(ticker, prices:)
    security = Security.create!(
      ticker: ticker,
      exchange_mic: "XNAS"
    )

    prices.each do |price|
      Security::Price.create!(
        security: security,
        date: price[:date],
        price: price[:price],
        currency: "USD"
      )
    end

    security
  end

  # VOO, WMT and AMZN with a price on each of the last five days, as the
  # holding calculator tests expect them.
  def load_prices
    @voo = Security.create!(ticker: "VOO", name: "Vanguard S&P 500 ETF")
    Security::Price.create!(security: @voo, date: 4.days.ago.to_date, price: 460)
    Security::Price.create!(security: @voo, date: 3.days.ago.to_date, price: 470)
    Security::Price.create!(security: @voo, date: 2.days.ago.to_date, price: 480)
    Security::Price.create!(security: @voo, date: 1.day.ago.to_date, price: 490)
    Security::Price.create!(security: @voo, date: Date.current, price: 500)

    @wmt = Security.create!(ticker: "WMT", name: "Walmart Inc.")
    Security::Price.create!(security: @wmt, date: 4.days.ago.to_date, price: 100)
    Security::Price.create!(security: @wmt, date: 3.days.ago.to_date, price: 100)
    Security::Price.create!(security: @wmt, date: 2.days.ago.to_date, price: 100)
    Security::Price.create!(security: @wmt, date: 1.day.ago.to_date, price: 100)
    Security::Price.create!(security: @wmt, date: Date.current, price: 100)

    @amzn = Security.create!(ticker: "AMZN", name: "Amazon.com Inc.")
    Security::Price.create!(security: @amzn, date: 4.days.ago.to_date, price: 200)
    Security::Price.create!(security: @amzn, date: 3.days.ago.to_date, price: 200)
    Security::Price.create!(security: @amzn, date: 2.days.ago.to_date, price: 200)
    Security::Price.create!(security: @amzn, date: 1.day.ago.to_date, price: 200)
    Security::Price.create!(security: @amzn, date: Date.current, price: 200)
  end
end
