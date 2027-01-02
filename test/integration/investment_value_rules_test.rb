require "test_helper"

# One set of rules for the values of a trade, a holding's cost basis and a
# security price, held on every path that writes them:
#
# - price 0 or more (0 records gifted or bonus shares), never text read as 0
# - a buy or sell moves units (qty not 0); income and fee rows may carry 0
# - fee 0 or more
# - values the columns cannot hold are refused, not a database error
#
# The models validate the rules (the database repeats the price sign for
# security prices, which are bulk-written), and this test calls each entry
# point with the same bad values.
# The last test lists every file that builds or bulk-writes trades or security
# prices; a new one fails it until the new path is covered here.
class InvestmentValueRulesTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    @account = accounts(:investment)
    @entry = entries(:trade)
  end

  # --- Web: new trade form ---

  test "the trade form refuses a negative price, text as price, no units and a negative fee" do
    sign_in @user

    [
      { price: -50 },
      { price: "abc" },
      { qty: 0 },
      { fee: -5 }
    ].each do |bad|
      assert_no_difference "Trade.count", bad.inspect do
        post trades_url(account_id: @account.id), params: { model: buy_params.merge(bad) }
      end
      assert_response :unprocessable_entity, bad.inspect
    end
  end

  test "the trade form refuses values the columns cannot hold instead of failing" do
    sign_in @user

    [
      { price: "10000000000" },
      { qty: "1000000000", price: "100000000" }
    ].each do |bad|
      assert_no_difference "Trade.count", bad.inspect do
        post trades_url(account_id: @account.id), params: { model: buy_params.merge(bad) }
      end
      assert_response :unprocessable_entity, bad.inspect
    end
  end

  test "the trade form records a buy at price 0" do
    sign_in @user

    assert_difference "Trade.count", 1 do
      post trades_url(account_id: @account.id), params: { model: buy_params.merge(price: 0) }
    end
    assert_equal 0, Trade.order(:created_at).last.price
  end

  # --- Web: trade edit drawer ---

  test "the edit drawer refuses the same values and keeps the trade" do
    sign_in @user
    before = @entry.trade.attributes.slice("qty", "price", "fee")

    [
      { qty: 10, price: -50 },
      { qty: 10, price: "abc" },
      { qty: 0, price: 20 },
      { qty: 10, price: 20, fee: -5 },
      { qty: "abc", price: 20 },
      { qty: "", price: 20 },
      { price: -50 }
    ].each do |bad|
      patch trade_url(@entry), params: { entry: { currency: "USD", entryable_attributes: { id: @entry.entryable_id }.merge(bad) } }

      assert_response :unprocessable_entity, bad.inspect
      assert_equal before, @entry.trade.reload.attributes.slice("qty", "price", "fee"), bad.inspect
    end
  end

  test "changing only the price recomputes the amount from the stored qty and side" do
    sign_in @user
    trade = @entry.trade
    qty = trade.qty

    patch trade_url(@entry), params: { entry: { currency: "USD", entryable_attributes: { id: @entry.entryable_id, price: 30 } } }

    @entry.reload
    assert_equal 30, @entry.trade.price
    assert_equal qty, @entry.trade.qty
    assert_equal qty * 30 + @entry.trade.fee, @entry.amount
  end

  test "a buy stored with no units before the rule still offers its qty field" do
    sign_in @user
    @entry.trade.update_columns(qty: 0, investment_activity_label: "Buy")

    get trade_url(@entry)

    assert_response :success
    assert_select "input[name='entry[entryable_attributes][qty]']"
    # Without a sign the label picks the side, so saving keeps it a buy.
    assert_select "select[name='entry[nature]'] option[selected][value='outflow']"
  end

  # --- API ---

  test "the API refuses a negative price and records price 0" do
    post "/api/v1/trades", params: { trade: api_buy_params.merge(price: -50) }, headers: api_headers
    assert_response :unprocessable_entity

    assert_difference "Trade.count", 1 do
      post "/api/v1/trades", params: { trade: api_buy_params.merge(price: 0) }, headers: api_headers
    end
    assert_response :created
  end

  test "the API refuses a value the columns cannot hold with a 422, not a 500" do
    post "/api/v1/trades", params: { trade: api_buy_params.merge(price: "10000000000") }, headers: api_headers

    assert_response :unprocessable_entity
  end

  # --- CSV trade import ---

  test "a CSV trade row with a negative price or no units is invalid and the import cannot publish" do
    import = imports(:trade)
    import.update!(
      account: @account,
      raw_file_str: <<~CSV,
        date,ticker,qty,price,currency
        01/01/2024,AAPL,10,-150.00,USD
        01/02/2024,AAPL,0,150,USD
        01/03/2024,AAPL,10,0,USD
      CSV
      date_col_label: "date", ticker_col_label: "ticker", qty_col_label: "qty", price_col_label: "price",
      date_format: "%m/%d/%Y", signage_convention: "inflows_positive"
    )
    import.generate_rows_from_csv
    rows = import.rows.reload.order(:source_row_number).to_a

    assert rows[0].invalid?
    assert rows[0].errors[:price].any?
    assert rows[1].invalid?
    assert rows[1].errors[:qty].any?
    assert rows[2].valid?, rows[2].errors.full_messages.to_sentence
    assert_not import.reload.publishable?
  end

  test "a labelled CSV income row is checked on its amount, and a Buy label sets the side" do
    import = imports(:trade)
    import.update!(
      account: @account,
      raw_file_str: <<~CSV,
        date,ticker,qty,price,amount,activity,currency
        01/01/2024,AAPL,0,0,12.34,Dividend,USD
        01/02/2024,AAPL,0,0,1000000000000000,Interest,USD
        01/03/2024,AAPL,-10,150,,Buy,USD
        01/04/2024,AAPL,0,150,,Sell,USD
      CSV
      date_col_label: "date", ticker_col_label: "ticker", qty_col_label: "qty", price_col_label: "price",
      amount_col_label: "amount", entity_type_col_label: "activity",
      date_format: "%m/%d/%Y", signage_convention: "inflows_positive"
    )
    import.generate_rows_from_csv
    rows = import.rows.reload.order(:source_row_number).to_a

    assert rows[0].valid?, rows[0].errors.full_messages.to_sentence
    assert rows[1].invalid?
    assert rows[1].errors[:amount].any?
    assert rows[2].valid?, rows[2].errors.full_messages.to_sentence
    assert rows[3].invalid?
    assert rows[3].errors[:qty].any?
  end

  # --- Provider syncs ---

  test "a provider trade the rules refuse is skipped and logged, not raised" do
    adapter = Account::ProviderImportAdapter.new(@account)

    assert_no_difference "Trade.count" do
      assert_difference "DebugLogEntry.count", 1 do
        result = adapter.import_trade(
          security: securities(:aapl), quantity: 10, price: -5, amount: -50, currency: "USD",
          date: Date.current, external_id: "bad-price-1", source: "plaid"
        )
        assert_nil result
      end
    end

    log = DebugLogEntry.order(:created_at).last
    assert_equal "provider_sync", log.category
    assert_equal @account, log.account

    # The refused row is not left behind to fail the account's next save.
    adapter.update_balance(balance: 1234)
    assert_equal 1234, @account.reload.balance
  end

  test "a provider cost basis the rules refuse is dropped and the holding still imported" do
    adapter = Account::ProviderImportAdapter.new(@account)

    holding = nil
    assert_difference "DebugLogEntry.count", 1 do
      holding = adapter.import_holding(
        security: securities(:aapl), quantity: 1, amount: 100, price: 100, cost_basis: -3,
        currency: "USD", date: Date.current - 3, external_id: "neg-cost-1", source: "plaid"
      )
    end

    assert holding.persisted?
    assert_nil holding.cost_basis
  end

  # --- Holding cost basis editor ---

  test "the cost basis editor refuses text and values the column cannot hold" do
    sign_in @user
    holding = holdings(:one)

    [ "abc", "10000000000000000" ].each do |bad|
      patch holding_path(holding), params: { holding: { per_share_cost_basis: bad } }

      assert_redirected_to account_path(holding.account, tab: "holdings")
      assert_equal I18n.t("holdings.update.error"), flash[:alert], bad
      assert_nil holding.reload.cost_basis, bad
    end
  end

  # --- Models and database ---

  test "the models refuse negative prices, fees and cost bases" do
    assert Trade.new(qty: 1, price: -1, currency: "USD", security: securities(:aapl)).invalid?
    assert Trade.new(qty: 1, price: 1, fee: -1, currency: "USD", security: securities(:aapl)).invalid?
    assert Trade.new(qty: 0, price: 1, currency: "USD", security: securities(:aapl), investment_activity_label: "Buy").invalid?
    assert Trade.new(qty: 0, price: 0, currency: "USD", security: securities(:aapl), investment_activity_label: "Dividend").valid?
    assert Security::Price.new(security: securities(:aapl), date: Date.current, price: -1, currency: "USD").invalid?
    assert Holding.new(account: @account, security: securities(:aapl), date: Date.current, qty: 1, price: 1, amount: 1,
                       currency: "USD", cost_basis: -1).invalid?
  end

  # The materializer bulk-writes holdings without validations, so a buy saved
  # at a negative price before the rules left a negative cost basis behind.
  test "a holding stored with a negative cost basis can still be remapped" do
    holding = holdings(:one)
    holding.update_column(:cost_basis, -5)
    target = Security.create!(ticker: "REMAPNEG", name: "Remap target", country_code: "US")

    holding.remap_security!(target)

    assert_equal target, holding.reload.security
    assert_equal(-5, holding.cost_basis)
  end

  test "a holding stored with a negative cost basis can still be remapped onto an existing holding" do
    holding = holdings(:one)
    holding.update_columns(cost_basis: -5, qty: 10)
    target = Security.create!(ticker: "REMAPNEG2", name: "Remap target", country_code: "US")
    existing = holding.account.holdings.create!(security: target, date: holding.date, currency: holding.currency,
                                                qty: 1, price: 10, amount: 10, cost_basis: 10)

    holding.remap_security!(target)

    assert_not Holding.exists?(holding.id)
    assert_equal 11, existing.reload.qty
    # A negative stored basis is not a known one, so the merged basis is unknown.
    assert_nil existing.cost_basis
  end

  test "a provider price the column cannot hold is dropped, not failing the batch" do
    security = Security.create!(ticker: "HUGEPX", name: "Huge price", country_code: "US")
    provider = mock
    quote = ->(date, price) { Provider::SecurityConcept::Price.new(symbol: "HUGEPX", date: date, price: price, currency: "USD", exchange_operating_mic: nil) }
    provider.stubs(:fetch_security_prices).returns(
      Provider::Response.new(success?: true, error: nil, data: [ quote.call(2.days.ago.to_date, 10), quote.call(1.day.ago.to_date, Security::Price::MAX_PRICE) ])
    )

    assert_difference "DebugLogEntry.count", 1 do
      Security::Price::Importer.new(security: security, security_provider: provider, start_date: 2.days.ago.to_date, end_date: 1.day.ago.to_date).import_provider_prices
    end

    prices = security.prices.order(:date).pluck(:price)
    assert_equal [ 10, 10 ], prices
  end

  test "the database refuses a negative security price from writers that skip validations" do
    assert_raises(ActiveRecord::StatementInvalid) do
      Security::Price.transaction(requires_new: true) do
        Security::Price.upsert_all(
          [ { security_id: securities(:aapl).id, date: Date.current - 500, price: -1, currency: "USD" } ],
          unique_by: %i[security_id date currency]
        )
      end
    end
  end

  test "an unlabelled provider row with no units is imported, not refused as a sell" do
    adapter = Account::ProviderImportAdapter.new(@account)

    entry = adapter.import_trade(
      security: securities(:aapl), quantity: 0, price: 0, amount: -3, currency: "USD",
      date: Date.current, external_id: "zero-unlabelled-1", source: "plaid"
    )

    assert entry.persisted?
    assert_nil entry.trade.investment_activity_label
  end

  test "a refused wallet trade keeps the movement's display-only entry" do
    display_only = @account.entries.create!(
      name: "Received", date: Date.current, amount: 0, currency: "USD",
      external_id: "wallet-1", source: OnchainWalletAccount::Processor::SOURCE, entryable: Transaction.new
    )
    processor = OnchainWalletAccount::Processor.allocate
    adapter = mock
    adapter.stubs(:import_trade).returns(nil)
    processor.stubs(:import_adapter).returns(adapter)
    processor.stubs(:account).returns(@account)
    processor.stubs(:currency).returns("USD")
    processor.stubs(:movement_name).returns("Received")

    # The repair pass writes inside its own transaction.
    assert_difference "DebugLogEntry.count", 1 do
      Entry.transaction do
        assert_nil processor.send(:write_trade, security: securities(:aapl), external_id: "wallet-1", date: Date.current, quantity: 1, price: 1)
      end
    end

    assert Entry.exists?(display_only.id)
    assert_equal "OnchainWalletAccount::Processor#write_trade", DebugLogEntry.order(:created_at).last.source
  end

  test "wallet quotes are positive and fit the price column after rounding" do
    processor = OnchainWalletAccount::Processor.allocate
    %w[-1 0 0.00001 invalid 999999999999999.99999 1000000000000000].each do |raw|
      assert_nil processor.send(:storable_price, raw), raw
    end
    assert_equal BigDecimal("0.0001"), processor.send(:storable_price, "0.0001")
  end

  # --- Every writer is known ---

  # Files that build or bulk-write trades or security prices, and how the
  # rules reach them. A new writer fails the test below: add it here with the
  # path the rules take, and a case above if it is a new entry point.
  KNOWN_WRITERS = {
    "app/controllers/trades_controller.rb" => "model validations; cases above",
    "app/controllers/transactions_controller.rb" => "convert to trade: own positive check, then model validations",
    "app/models/account/provider_import_adapter.rb" => "refused rows skipped and logged; case above",
    "app/models/binance_account/processor.rb" => "model validations; the row's rescue skips it",
    "app/models/coinbase_account/processor.rb" => "model validations; the row's rescue skips it",
    "app/models/demo/generator.rb" => "demo data, model validations",
    "app/models/family/data_importer.rb" => "model validations",
    "app/models/holding/portfolio_cache.rb" => "in-memory prices only, never saved",
    "app/models/import/row.rb" => "builds a Trade only to check a CSV row; case above",
    "app/models/kraken_account/ledger_processor.rb" => "model validations; the row's rescue skips it",
    "app/models/kraken_account/processor.rb" => "model validations; the row's rescue skips it",
    "app/models/onchain_wallet_account/processor.rb" => "storable_price checks quotes before bulk writes; trades use the adapter; cases above",
    "app/models/qif_import.rb" => "Trade.import! validates",
    "app/models/security/manual_price_import.rb" => "own row checks (price > 0) and database constraint",
    "app/models/security/price/importer.rb" => "drops prices <= 0 or too large before upsert_all; database constraint; case above",
    "app/models/security/provided.rb" => "caches only prices the model accepts",
    "app/models/trade/create_form.rb" => "model validations; cases above",
    "app/models/trade_import.rb" => "row checks and Trade.import! validates; case above"
  }.freeze

  WRITER_PATTERN = /
    Trade\.(new|create!?|import!?|insert_all!?|upsert_all)\b |
    Security::Price\.(new|create!?|import!?|insert_all!?|upsert_all|find_or_create_by!?|find_or_initialize_by)\b |
    \bprices\.(create!?|new|build|insert_all!?|upsert_all|find_or_create_by!?|find_or_initialize_by)\b
  /x

  test "every file that writes trades or security prices is covered by these rules" do
    writers = Dir[Rails.root.join("{app,lib}/**/*.{rb,rake}")].select { |path| File.read(path).match?(WRITER_PATTERN) }
    writers = writers.map { |path| Pathname(path).relative_path_from(Rails.root).to_s }.sort

    new_writers = writers - KNOWN_WRITERS.keys
    assert_empty new_writers, "New trade or security price writers: check them against the rules above and add them to KNOWN_WRITERS"

    gone = KNOWN_WRITERS.keys - writers
    assert_empty gone, "No longer writers, remove from KNOWN_WRITERS"
  end

  private
    def buy_params
      { type: "buy", date: Date.current, manual_ticker: "RULEX", qty: 10, price: 20, fee: 0, currency: "USD" }
    end

    def api_buy_params
      { account_id: @account.id, type: "buy", date: Date.current, qty: 10, price: 20, currency: "USD", manual_ticker: "RULEX" }
    end

    def api_headers
      @api_key ||= ApiKey.create!(user: @user, name: "rules", key: ApiKey.generate_secure_key, scopes: %w[read_write], source: "web")
      { "X-Api-Key" => @api_key.plain_key }
    end
end
