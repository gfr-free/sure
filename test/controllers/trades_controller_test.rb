require "test_helper"

class TradesControllerTest < ActionDispatch::IntegrationTest
  include ActionView::RecordIdentifier
  include EntryableResourceInterfaceTest, EntriesTestHelper
  include GoalPledgeTestHelper

  setup do
    sign_in @user = users(:family_admin)
    @entry = entries(:trade)
  end

  # A zero-quantity trade edits its amount directly. The value is a Money,
  # whose to_s is the formatted "$1,234.56", so the field showed that text,
  # marked itself invalid and blocked every save of the form.
  test "a zero-quantity trade's amount field holds a plain number" do
    @entry.trade.update!(qty: 0)
    @entry.update!(amount: -1234.56)

    get trade_url(@entry)

    assert_response :success
    assert_equal "1234.56", css_select("input[name='entry[amount]']").first["value"]
  end

  # The header used to read the amount's sign and call every trade a buy or a
  # sell, so an inbound transfer — Questrade journals one, and so do the
  # self-custody wallets — was shown as a purchase it never was.
  test "the header calls a labelled trade what it is, not a buy or a sell" do
    @entry.trade.update!(investment_activity_label: "Transfer")

    get trade_url(@entry)

    assert_response :success
    # Scoped to the header's own line: "Buy" also appears in the quick-edit
    # picker further down the page.
    assert_select "span.text-secondary.text-sm", text: I18n.t("trades.header.transfer")
    assert_select "span.text-secondary.text-sm", text: I18n.t("trades.header.buy"), count: 0
  end

  # A quote in the listing's currency was shown and netted against the trade's
  # price as if both were in the trade's currency. 10 bought at 180 EUR, quoted
  # at 200 USD, USD->EUR 0.9: the position is worth what it cost.
  test "the header converts a quote in another currency to the trade's" do
    @entry.update!(amount: 1800, currency: "EUR")
    @entry.trade.update!(qty: 10, price: 180, fee: 0, currency: "EUR")
    Security.any_instance.stubs(:current_price).returns(Money.new(200, "USD"))
    ExchangeRate.create!(from_currency: "USD", to_currency: "EUR", date: Date.current, rate: 0.9)

    get trade_url(@entry)

    assert_response :success
    assert_select "dd", text: /#{Regexp.escape(Money.new(180, "EUR").format)}\s*\(#{Regexp.escape(Money.new(200, "USD").format)}\)/
    assert_select "dd p", text: I18n.t("shared.trend_change.no_change")
  end

  test "the German header localizes supported provider activity labels" do
    @user.update!(locale: "de")

    translations = {
      "Buy" => "Kaufen",
      "Contribution" => "Einlage",
      "Dividend" => "Dividende",
      "Exchange" => "Umtausch",
      "Fee" => "Gebühr",
      "Interest" => "Zinsen",
      "Other" => "Sonstige",
      "Reinvestment" => "Reinvestition",
      "Sell" => "Verkaufen",
      "Sweep In" => "Sweep In",
      "Sweep Out" => "Sweep Out",
      "Transfer" => "Überweisung",
      "Withdrawal" => "Entnahme"
    }

    assert_equal Trade::ACTIVITY_LABELS.sort, translations.keys.sort

    translations.each do |activity_label, translation|
      key = activity_label.parameterize(separator: "_")

      assert_equal translation,
                   I18n.t("trades.header.#{key}", locale: :de, fallback: false, default: nil)

      @entry.trade.update!(investment_activity_label: activity_label)

      get trade_url(@entry)

      assert_response :success
      assert_select "span.text-secondary.text-sm", text: translation
    end
  end

  test "an unlabelled trade still reads from the amount" do
    @entry.trade.update!(investment_activity_label: nil)

    get trade_url(@entry)

    assert_response :success
    expected = @entry.amount.positive? ? I18n.t("trades.header.buy") : I18n.t("trades.header.sell")
    assert_select "span.text-secondary.text-sm", text: expected
  end

  # A label this view has no wording for must not blank the line out.
  test "an unknown label falls back rather than rendering nothing" do
    @entry.trade.update!(investment_activity_label: "Sweep In")
    I18n.backend.store_translations(:en, trades: { header: { sweep_in: nil } })

    get trade_url(@entry)

    assert_response :success
    expected = @entry.amount.positive? ? I18n.t("trades.header.buy") : I18n.t("trades.header.sell")
    assert_select "span.text-secondary.text-sm", text: expected
  ensure
    I18n.reload!
  end

  test "updates trade entry" do
    assert_no_difference [ "Entry.count", "Trade.count" ] do
      patch trade_url(@entry), params: {
        entry: {
          currency: "USD",
          entryable_attributes: {
            id: @entry.entryable_id,
            qty: 20,
            price: 20
          }
        }
      }
    end

    @entry.reload

    assert_enqueued_with job: SyncJob

    assert_equal 20, @entry.trade.qty
    assert_equal 20, @entry.trade.price
    assert_equal "USD", @entry.currency

    assert_redirected_to account_url(@entry.account)
  end

  test "creates deposit entry" do
    from_account = accounts(:depository) # Account the deposit is coming from

    assert_difference -> { Entry.count } => 2,
                      -> { Transaction.count } => 2,
                      -> { Transfer.count } => 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "deposit",
          date: Date.current,
          amount: 10,
          currency: "USD",
          transfer_account_id: from_account.id
        }
      }
    end

    assert_redirected_to @entry.account
  end

  # A deposit or withdrawal books an entry on the other account too, so that
  # account needs write permission, not just the investment account.
  test "a withdrawal cannot book into an account the member may only read" do
    sign_in_as_member_with_writable_investment

    assert_no_difference [ "Entry.count", "Transfer.count" ] do
      post trades_url(account_id: @investment.id), params: {
        model: { type: "withdrawal", date: Date.current, amount: 10, currency: "USD", transfer_account_id: accounts(:credit_card).id }
      }
    end

    assert_equal I18n.t("accounts.not_authorized"), flash[:alert]
  end

  test "a deposit cannot draw from another member's private account" do
    sign_in_as_member_with_writable_investment

    assert_no_difference [ "Entry.count", "Transfer.count" ] do
      post trades_url(account_id: @investment.id), params: {
        model: { type: "deposit", date: Date.current, amount: 10, currency: "USD", transfer_account_id: accounts(:connected).id }
      }
    end

    assert_response :not_found
  end

  test "a member can still book a withdrawal into an account shared with full control" do
    sign_in_as_member_with_writable_investment

    assert_difference -> { Transfer.count } => 1 do
      post trades_url(account_id: @investment.id), params: {
        model: { type: "withdrawal", date: Date.current, amount: 10, currency: "USD", transfer_account_id: accounts(:depository).id }
      }
    end

    assert_redirected_to @investment
  end

  # The price and the fee each had a model[currency] picker, and the fee's,
  # submitted last, overrode the currency picked for the price.
  test "a buy form submits one currency, the price's, which the fee follows" do
    get new_trade_url(account_id: @entry.account_id, type: "buy")

    assert_response :success
    assert_select "select[name='model[currency]']", count: 1
    assert_select "[data-money-field-currency-source-value] input[name='model[fee]']"
  end

  test "the transfer account picker only offers accounts the member may write to" do
    sign_in_as_member_with_writable_investment

    get new_trade_url(account_id: @investment.id, type: "withdrawal")

    assert_response :success
    assert_select "input[type=hidden][name='model[transfer_account_id]']"
    assert_select "[role=option][data-value='#{accounts(:depository).id}']"
    assert_select "[role=option][data-value='#{accounts(:credit_card).id}']", count: 0
    assert_select "[role=option][data-value='#{accounts(:connected).id}']", count: 0
  end

  test "creates withdrawal entry" do
    to_account = accounts(:depository) # Account the withdrawal is going to

    assert_difference -> { Entry.count } => 2,
                      -> { Transaction.count } => 2,
                      -> { Transfer.count } => 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "withdrawal",
          date: Date.current,
          amount: 10,
          currency: "USD",
          transfer_account_id: to_account.id
        }
      }
    end

    assert_redirected_to @entry.account
  end

  test "deposit and withdrawal has optional transfer account" do
    assert_difference -> { Entry.count } => 1,
                      -> { Transaction.count } => 1,
                      -> { Transfer.count } => 0 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "withdrawal",
          date: Date.current,
          amount: 10,
          currency: "USD"
        }
      }
    end

    created_entry = Entry.order(created_at: :desc).first

    assert created_entry.amount.positive?
    assert_redirected_to @entry.account
  end

  test "creates interest entry as trade with synthetic cash security when no ticker given" do
    assert_difference [ "Entry.count", "Trade.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "interest",
          date: Date.current,
          amount: 10,
          currency: "USD"
        }
      }
    end

    created_entry = Entry.order(created_at: :desc).first

    assert created_entry.amount.negative?
    assert created_entry.trade?
    assert created_entry.trade.security.cash?
    assert_equal "Interest", created_entry.name
    assert_redirected_to @entry.account
  end

  test "creates interest entry as trade with security when ticker given" do
    assert_difference [ "Entry.count", "Trade.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "interest",
          date: Date.current,
          amount: 10,
          currency: "USD",
          ticker: "AAPL|XNAS"
        }
      }
    end

    created_entry = Entry.order(created_at: :desc).first

    assert created_entry.amount.negative?
    assert created_entry.trade?
    assert_equal "AAPL", created_entry.trade.security.ticker
    assert_equal "Interest: AAPL", created_entry.name
    assert_redirected_to @entry.account
  end

  test "creates dividend entry as trade with required security" do
    assert_difference [ "Entry.count", "Trade.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "dividend",
          date: Date.current,
          amount: 25,
          currency: "USD",
          ticker: "AAPL|XNAS"
        }
      }
    end

    created_entry = Entry.order(created_at: :desc).first

    assert created_entry.amount.negative?
    assert created_entry.trade?
    assert_equal 0, created_entry.trade.qty
    assert_equal "AAPL", created_entry.trade.security.ticker
    assert_equal "Dividend: AAPL", created_entry.name
    assert_equal "Dividend", created_entry.trade.investment_activity_label
    assert_redirected_to @entry.account
  end

  test "creating dividend without security returns error" do
    assert_no_difference [ "Entry.count", "Trade.count" ] do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "dividend",
          date: Date.current,
          amount: 25,
          currency: "USD"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "creates trade buy entry with fee" do
    assert_difference [ "Entry.count", "Trade.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy",
          date: Date.current,
          ticker: "NVDA (NASDAQ)",
          qty: 10,
          price: 20,
          fee: 9.95,
          currency: "USD"
        }
      }
    end

    created_entry = Entry.order(created_at: :desc).first

    assert_in_delta 209.95, created_entry.amount.to_f, 0.001
    assert_in_delta 9.95, created_entry.trade.fee.to_f, 0.001
    assert_redirected_to account_url(created_entry.account)
  end

  test "creates trade sell entry with fee" do
    assert_difference [ "Entry.count", "Trade.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "sell",
          date: Date.current,
          ticker: "AAPL (NYSE)",
          qty: 10,
          price: 20,
          fee: 9.95,
          currency: "USD"
        }
      }
    end

    created_entry = Entry.order(created_at: :desc).first

    # sell: signed_amount = -10 * 20 + 9.95 = -190.05
    assert_in_delta(-190.05, created_entry.amount.to_f, 0.001)
    assert_in_delta 9.95, created_entry.trade.fee.to_f, 0.001
    assert_redirected_to account_url(created_entry.account)
  end

  test "creates trade buy entry without fee defaults to zero" do
    post trades_url(account_id: @entry.account_id), params: {
      model: {
        type: "buy",
        date: Date.current,
        ticker: "NVDA (NASDAQ)",
        qty: 10,
        price: 20,
        currency: "USD"
      }
    }

    created_entry = Entry.order(created_at: :desc).first

    assert_in_delta 200, created_entry.amount.to_f, 0.001
    assert_equal 0, created_entry.trade.fee.to_f
  end

  test "update includes fee in amount" do
    patch trade_url(@entry), params: {
      entry: {
        currency: "USD",
        nature: "outflow",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 10,
          price: 20,
          fee: 9.95
        }
      }
    }

    @entry.reload

    assert_in_delta 209.95, @entry.amount.to_f, 0.001
    assert_in_delta 9.95, @entry.trade.fee.to_f, 0.001
  end

  test "buys a catalogue coin by product and size" do
    assert_difference [ "Entry.count", "Trade.count", "BullionSpec.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "bullion", bullion_product: "krugerrand", bullion_size: "1-2oz",
          date: Date.current, qty: 2, price: 1500, currency: "USD"
        }
      }
    end

    entry = Entry.order(created_at: :desc).first
    trade = entry.trade
    assert_equal BullionSpec.catalog.find_by!(catalog_key: "krugerrand", size_key: "1-2oz").security, trade.security
    assert_equal 2, trade.qty
    assert_equal "Buy 2 pcs of Krugerrand 1/2 oz", entry.name
    assert_redirected_to account_url(@entry.account)
  end

  test "buys a bar by its entered weight" do
    assert_difference [ "Entry.count", "Trade.count", "BullionSpec.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "bullion", bullion_product: "gold_bar", bullion_weight: "100", bullion_weight_unit: "g",
          date: Date.current, qty: 1, price: 12000, currency: "USD"
        }
      }
    end

    entry = Entry.order(created_at: :desc).first
    spec = entry.trade.security.bullion_spec
    assert_equal "gold_bar", spec.catalog_key
    assert_equal BigDecimal("100"), spec.fine_weight_grams
    assert_equal "Buy 1 pcs of Gold bar 100 g", entry.name
    assert_redirected_to account_url(@entry.account)
  end

  test "a kilo bar bought as 1000 g lands on the same bar as one bought as 1 kg" do
    [ [ "1", "kg" ], [ "1000", "g" ] ].each do |weight, unit|
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "bullion", bullion_choice: "product:gold_bar", bullion_weight: weight, bullion_weight_unit: unit,
          date: Date.current, qty: 1, price: 120000, currency: "USD"
        }
      }
    end

    securities = Entry.order(created_at: :desc).limit(2).map { |entry| entry.trade.security }
    assert_equal 1, securities.uniq.size
    assert_equal BigDecimal("1000"), securities.first.bullion_spec.fine_weight_grams
  end

  test "many decimals are kept in the price of a coin trade" do
    post trades_url(account_id: @entry.account_id), params: {
      model: {
        type: "buy", holding_kind: "bullion", bullion_choice: "product:krugerrand", bullion_size: "1oz",
        date: Date.current, qty: "3", price: "1234.56789", currency: "USD"
      }
    }

    entry = Entry.order(created_at: :desc).first
    assert_equal BigDecimal("3"), entry.trade.qty
    assert_equal BigDecimal("1234.56789"), entry.trade.price
    assert_equal "Buy 3 pcs of Krugerrand 1 oz", entry.name
  end

  test "a fractional number of coins or bars is refused" do
    [
      { bullion_choice: "product:krugerrand", bullion_size: "1oz", qty: "1.5" },
      { bullion_choice: "product:gold_bar", bullion_weight: "100", bullion_weight_unit: "g", qty: "0.000000000123456789" }
    ].each do |fields|
      assert_no_difference [ "Entry.count", "Trade.count" ] do
        post trades_url(account_id: @entry.account_id), params: {
          model: { type: "buy", holding_kind: "bullion", date: Date.current, price: "100", currency: "USD" }.merge(fields)
        }
      end
      assert_response :unprocessable_entity, "qty #{fields[:qty]} should be refused"
    end
  end

  test "selling a fractional number of pieces is refused as well" do
    post trades_url(account_id: @entry.account_id), params: {
      model: {
        type: "sell", holding_kind: "bullion", bullion_choice: "product:krugerrand", bullion_size: "1oz",
        date: Date.current, qty: "0.5", price: "100", currency: "USD"
      }
    }

    assert_response :unprocessable_entity
  end

  test "the bullion quantity field asks for whole pieces, the security one does not" do
    get new_trade_url(account_id: @entry.account_id, type: "buy", holding_kind: "bullion")
    assert_select "input[name='model[qty]'][step='1'][min='1']"

    get new_trade_url(account_id: @entry.account_id, type: "buy", holding_kind: "security")
    assert_select "input[name='model[qty]'][step='any']"
  end

  test "a custom coin heavier than 100 kg is a form error, not a crash" do
    assert_no_difference [ "Entry.count", "BullionSpec.count", "Security.count" ] do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "bullion", bullion_choice: BullionSpec::Choice::NEW_CUSTOM,
          custom_bullion_name: "Typo", custom_bullion_metal: "XAU", custom_bullion_fine_grams: "123456789012345",
          date: Date.current, qty: 1, price: 100, currency: "USD"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "a new custom coin keeps a face value typed with a comma in a foreign currency" do
    assert_difference [ "Entry.count", "BullionSpec.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "bullion", bullion_choice: BullionSpec::Choice::NEW_CUSTOM,
          custom_bullion_name: "5 Franken", custom_bullion_metal: "XAG", custom_bullion_fine_grams: "13,5",
          custom_bullion_face_value: "5,5", custom_bullion_face_value_currency: "CHF",
          date: Date.current, qty: 1, price: 30, currency: "USD"
        }
      }
    end

    spec = @user.family.bullion_specs.custom.order(:created_at).last
    assert_equal BigDecimal("13.5"), spec.fine_weight_grams
    assert_equal Money.new(BigDecimal("5.5"), "CHF"), spec.nominal_value
  end

  test "an invalid face value is a form error and creates nothing" do
    [ [ "abc", "EUR" ], [ "-20", "EUR" ], [ "0", "EUR" ], [ "1.234,56", "EUR" ], [ "20", "XYZ" ] ].each do |value, currency|
      assert_no_difference [ "Entry.count", "BullionSpec.count", "Security.count" ], "#{value} #{currency}" do
        post trades_url(account_id: @entry.account_id), params: {
          model: {
            type: "buy", holding_kind: "bullion", bullion_choice: BullionSpec::Choice::NEW_CUSTOM,
            custom_bullion_name: "Coin", custom_bullion_metal: "XAG", custom_bullion_fine_grams: "10",
            custom_bullion_face_value: value, custom_bullion_face_value_currency: currency,
            date: Date.current, qty: 1, price: 30, currency: "USD"
          }
        }
      end

      assert_response :unprocessable_entity
    end
  end

  test "a bar without a valid weight creates nothing" do
    assert_no_difference [ "Entry.count", "BullionSpec.count", "Security.count" ] do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "bullion", bullion_product: "silver_bar", bullion_weight: "0", bullion_weight_unit: "g",
          date: Date.current, qty: 1, price: 900, currency: "USD"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "buys a new custom coin created inline" do
    assert_difference [ "Entry.count", "Trade.count" ], 1 do
      assert_difference -> { @user.family.bullion_specs.custom.count }, 1 do
        post trades_url(account_id: @entry.account_id), params: {
          model: {
            type: "buy", holding_kind: "custom_bullion", custom_bullion_id: "new",
            custom_bullion_name: "20 Mark Wilhelm II", custom_bullion_metal: "XAU", custom_bullion_fine_grams: "7.168",
            date: Date.current, qty: 1, price: 900, currency: "USD"
          }
        }
      end
    end

    spec = @user.family.bullion_specs.custom.last
    assert_equal "20 Mark Wilhelm II", spec.name
    assert_equal BigDecimal("7.168"), spec.fine_weight_grams
    assert_equal spec.security, Entry.order(created_at: :desc).first.trade.security
  end

  test "buys an existing custom coin of the family" do
    spec = BullionSpec.create_custom!(family: @user.family, name: "Vreneli 20 Fr", metal: "XAU", fine_weight_grams: 5.806)

    assert_difference "Trade.count", 1 do
      assert_no_difference "BullionSpec.count" do
        post trades_url(account_id: @entry.account_id), params: {
          model: {
            type: "buy", holding_kind: "custom_bullion", custom_bullion_id: spec.id,
            date: Date.current, qty: 3, price: 700, currency: "USD"
          }
        }
      end
    end

    assert_equal spec.security, Entry.order(created_at: :desc).first.trade.security
  end

  test "a ticker of another family's custom coin is not accepted as a security" do
    other = BullionSpec.create_custom!(family: families(:empty), name: "Private coin", metal: "XAU", fine_weight_grams: 5)

    assert_no_difference "Trade.count" do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "security", manual_ticker: other.security.ticker,
          date: Date.current, qty: 1, price: 700, currency: "USD"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "a ticker of the family's own custom coin resolves to that coin" do
    spec = BullionSpec.create_custom!(family: @user.family, name: "Own coin", metal: "XAU", fine_weight_grams: 5)

    assert_difference "Trade.count", 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "security", manual_ticker: spec.security.ticker,
          date: Date.current, qty: 1, price: 700, currency: "USD"
        }
      }
    end

    assert_equal spec.security, Entry.order(created_at: :desc).first.trade.security
  end

  test "an invalid custom coin creates neither the coin nor the trade" do
    assert_no_difference [ "Entry.count", "BullionSpec.count", "Security.count" ] do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "custom_bullion", custom_bullion_id: "new",
          custom_bullion_name: "", custom_bullion_metal: "XAU", custom_bullion_fine_grams: "7",
          date: Date.current, qty: 1, price: 900, currency: "USD"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "a custom coin is dropped again when its trade does not save" do
    assert_no_difference [ "Entry.count", "BullionSpec.count", "Security.count" ] do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "custom_bullion", custom_bullion_id: "new",
          custom_bullion_name: "Ducat", custom_bullion_metal: "XAU", custom_bullion_fine_grams: "3.44",
          date: "", qty: 1, price: 900, currency: "USD"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "another family's custom coin cannot be traded" do
    other_spec = BullionSpec.create_custom!(family: families(:empty), name: "Other coin", metal: "XAG", fine_weight_grams: 31)

    assert_no_difference "Trade.count" do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "custom_bullion", custom_bullion_id: other_spec.id,
          date: Date.current, qty: 1, price: 30, currency: "USD"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "the new trade form offers securities or precious metal" do
    get new_trade_url(account_id: @entry.account_id, type: "buy")

    assert_response :success
    assert_select "select[name='model[holding_kind]'] option", count: 2
    assert_select "select[name='model[holding_kind]'] option[value='custom_bullion']", count: 0
  end

  test "the new trade form lists my coins, catalogue coins, bars and a new coin in one picker" do
    spec = BullionSpec.create_custom!(family: @user.family, name: "Vreneli 20 Fr", metal: "XAU", fine_weight_grams: 5.806)

    get new_trade_url(account_id: @entry.account_id, type: "buy", holding_kind: "bullion")

    assert_response :success
    assert_select "select[name='model[bullion_choice]']" do
      assert_select "optgroup[label='#{I18n.t("trades.form.bullion_groups.custom")}'] option[value='custom:#{spec.id}']", text: "Vreneli 20 Fr"
      assert_select "optgroup[label='#{I18n.t("trades.form.bullion_groups.bar")}'] option[value='product:gold_bar']"
      assert_select "option[value='#{BullionSpec::Choice::NEW_CUSTOM}']"
      assert_select "option[selected][value='product:krugerrand']"
    end
    assert_select "input[name='model[manual_ticker]']", count: 0
  end

  test "the new trade form shows the sizes of a catalogue coin" do
    get new_trade_url(account_id: @entry.account_id, type: "buy", holding_kind: "bullion", bullion_choice: "product:panda")

    assert_response :success
    assert_select "select[name='model[bullion_choice]'] option[selected][value='product:panda']"
    assert_select "select[name='model[bullion_size]'] option[value='30g']"
  end

  test "the new trade form asks for a weight instead of a size for bars" do
    get new_trade_url(account_id: @entry.account_id, type: "buy", holding_kind: "bullion", bullion_choice: "product:platinum_bar")

    assert_response :success
    assert_select "input[name='model[bullion_weight]']"
    assert_select "select[name='model[bullion_weight_unit]'] option[value='oz']"
    assert_select "select[name='model[bullion_size]']", count: 0
  end

  test "the new trade form offers inline custom coin fields" do
    get new_trade_url(account_id: @entry.account_id, type: "buy", holding_kind: "bullion", bullion_choice: BullionSpec::Choice::NEW_CUSTOM)

    assert_response :success
    assert_select "input[name='model[custom_bullion_name]']"
    assert_select "select[name='model[custom_bullion_metal]']"
    assert_select "input[name='model[custom_bullion_fine_grams]']"
    assert_select "input[name='model[custom_bullion_face_value]']:not([required])"
    assert_select "select[name='model[custom_bullion_face_value_currency]']"
  end

  test "an existing custom coin needs no further fields" do
    spec = BullionSpec.create_custom!(family: @user.family, name: "Vreneli 20 Fr", metal: "XAU", fine_weight_grams: 5.806)

    get new_trade_url(account_id: @entry.account_id, type: "buy", holding_kind: "bullion", bullion_choice: "custom:#{spec.id}")

    assert_response :success
    assert_select "input[name='model[custom_bullion_name]']", count: 0
    assert_select "select[name='model[bullion_size]']", count: 0
  end

  test "buys from the precious metal picker" do
    spec = BullionSpec.create_custom!(family: @user.family, name: "Vreneli 20 Fr", metal: "XAU", fine_weight_grams: 5.806)

    post trades_url(account_id: @entry.account_id), params: {
      model: {
        type: "buy", holding_kind: "bullion", bullion_choice: "product:krugerrand", bullion_size: "1oz",
        date: Date.current, qty: 1, price: 3000, currency: "USD"
      }
    }
    assert_equal "krugerrand", Entry.order(created_at: :desc).first.trade.security.bullion_spec.catalog_key

    post trades_url(account_id: @entry.account_id), params: {
      model: {
        type: "buy", holding_kind: "bullion", bullion_choice: "custom:#{spec.id}",
        date: Date.current, qty: 2, price: 700, currency: "USD"
      }
    }
    assert_equal spec.security, Entry.order(created_at: :desc).first.trade.security

    assert_difference -> { @user.family.bullion_specs.custom.count }, 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy", holding_kind: "bullion", bullion_choice: BullionSpec::Choice::NEW_CUSTOM,
          custom_bullion_name: "Ducat", custom_bullion_metal: "XAU", custom_bullion_fine_grams: "3.44",
          date: Date.current, qty: 1, price: 400, currency: "USD"
        }
      }
    end
    assert_redirected_to account_url(@entry.account)
  end

  # The drawer's price and fee share one auto-submitting form, so saving
  # either sends back the price as displayed.
  test "the drawer shows the stored price unrounded and a zero fee as empty" do
    @entry.trade.update!(price: 3.224201, fee: 0)

    get trade_url(@entry)

    assert_select "input[name='entry[entryable_attributes][price]'][value='3.224201']"
    fee = css_select("input[name='entry[entryable_attributes][fee]']").first
    assert_nil fee["value"]
    assert_equal "0", fee["placeholder"]
  end

  test "the drawer pads a whole price to the currency's decimals" do
    @entry.trade.update!(price: 150, fee: 9.95)

    get trade_url(@entry)

    assert_select "input[name='entry[entryable_attributes][price]'][value='150.00']"
    assert_select "input[name='entry[entryable_attributes][fee]'][value='9.95']"
  end

  test "a fee left empty in the drawer saves as zero" do
    @entry.trade.update!(fee: 5)

    patch trade_url(@entry), params: {
      entry: {
        currency: "USD",
        nature: "outflow",
        entryable_attributes: { id: @entry.entryable_id, qty: 10, price: "3.224201", fee: "" }
      }
    }

    @entry.reload
    assert_equal 0, @entry.trade.fee
    assert_equal BigDecimal("3.224201"), @entry.trade.price
    assert_equal BigDecimal("32.2420"), @entry.amount
  end

  test "creates trade buy entry" do
    assert_difference [ "Entry.count", "Trade.count", "Security.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "buy",
          date: Date.current,
          ticker: "NVDA (NASDAQ)",
          qty: 10,
          price: 10,
          currency: "USD"
        }
      }
    end

    created_entry = Entry.order(created_at: :desc).first

    assert created_entry.amount.positive?
    assert created_entry.trade.qty.positive?
    assert_equal "Entry created", flash[:notice]
    assert_enqueued_with job: SyncJob
    assert_redirected_to account_url(created_entry.account)
  end

  test "creates trade sell entry" do
    assert_difference [ "Entry.count", "Trade.count" ], 1 do
      post trades_url(account_id: @entry.account_id), params: {
        model: {
          type: "sell",
          ticker: "AAPL (NYSE)",
          date: Date.current,
          currency: "USD",
          qty: 10,
          price: 10
        }
      }
    end

    created_entry = Entry.order(created_at: :desc).first

    assert created_entry.amount.negative?
    assert created_entry.trade.qty.negative?
    assert_equal "Entry created", flash[:notice]
    assert_enqueued_with job: SyncJob
    assert_redirected_to account_url(created_entry.account)
  end

  test "unlock clears protection flags on user-modified entry" do
    # Mark as protected with locked_attributes on both entry and entryable
    @entry.update!(user_modified: true, locked_attributes: { "name" => Time.current.iso8601 })
    @entry.trade.update!(locked_attributes: { "qty" => Time.current.iso8601 })

    assert @entry.reload.protected_from_sync?

    post unlock_trade_path(@entry.trade)

    assert_redirected_to account_path(@entry.account)
    assert_equal "Entry unlocked. It may be updated on next sync.", flash[:notice]

    @entry.reload
    assert_not @entry.user_modified?
    assert_empty @entry.locked_attributes, "Entry locked_attributes should be cleared"
    assert_empty @entry.trade.locked_attributes, "Trade locked_attributes should be cleared"
    assert_not @entry.protected_from_sync?
  end

  test "unlock clears import_locked flag" do
    @entry.update!(import_locked: true)

    assert @entry.reload.protected_from_sync?

    post unlock_trade_path(@entry.trade)

    assert_redirected_to account_path(@entry.account)
    @entry.reload
    assert_not @entry.import_locked?
    assert_not @entry.protected_from_sync?
  end

  test "update locks saved attributes" do
    assert_not @entry.user_modified?
    assert_empty @entry.trade.locked_attributes

    patch trade_url(@entry), params: {
      entry: {
        currency: "USD",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 50,
          price: 25
        }
      }
    }

    @entry.reload
    assert @entry.user_modified?
    assert @entry.trade.locked_attributes.key?("qty")
    assert @entry.trade.locked_attributes.key?("price")
  end

  test "turbo stream update includes lock icon for protected entry" do
    assert_not @entry.user_modified?

    patch trade_url(@entry), params: {
      entry: {
        currency: "USD",
        nature: "outflow",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 50,
          price: 25
        }
      }
    }, as: :turbo_stream

    assert_response :success
    assert_match(/turbo-stream/, response.content_type)
    # The turbo stream should contain the lock icon link with protection tooltip
    assert_match(/title="Protected from sync"/, response.body)
    # And should contain the lock SVG (the path for lock icon)
    assert_match(/M7 11V7a5 5 0 0 1 10 0v4/, response.body)
  end

  test "quick edit badge update locks activity label" do
    assert_not @entry.user_modified?
    assert_empty @entry.trade.locked_attributes
    original_label = @entry.trade.investment_activity_label

    # Mimic the quick edit badge JSON request
    patch trade_url(@entry),
      params: {
        entry: {
          entryable_attributes: {
            id: @entry.entryable_id,
            investment_activity_label: original_label == "Buy" ? "Sell" : "Buy"
          }
        }
      }.to_json,
      headers: {
        "Content-Type" => "application/json",
        "Accept" => "text/vnd.turbo-stream.html"
      }

    assert_response :success
    assert_match(/turbo-stream/, response.content_type)
    # The turbo stream should contain the lock icon
    assert_match(/title="Protected from sync"/, response.body)

    @entry.reload
    assert @entry.user_modified?, "Entry should be marked as user_modified"
    assert @entry.trade.locked_attributes.key?("investment_activity_label"), "investment_activity_label should be locked"
    assert @entry.protected_from_sync?, "Entry should be protected from sync"
  end

  test "turbo stream update replaces the entry row with the compact partial when compact preview is enabled" do
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => true, "transactions_compact" => true, "transactions_group_by_date" => true))

    patch trade_url(@entry), params: {
      entry: {
        currency: "USD",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 50,
          price: 25
        }
      }
    }, as: :turbo_stream

    assert_response :success
    assert_match(/turbo-stream/, response.content_type)
    doc = Nokogiri::HTML::Document.parse(response.body)
    entry_row_stream = doc.css("turbo-stream[action='replace']").find { |s| s["target"] == dom_id(@entry) }
    assert entry_row_stream.present?, "Expected a turbo-stream replacing the entry row"
    # Compact partial renders a flex row; the full-size partial renders a grid-cols-12 row instead
    assert_no_match(/grid-cols-12/, entry_row_stream.to_html)
  end

  test "turbo stream update replaces the entry row with the full-size partial when compact preview is disabled" do
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => false, "transactions_compact" => true, "transactions_group_by_date" => true))

    patch trade_url(@entry), params: {
      entry: {
        currency: "USD",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 50,
          price: 25
        }
      }
    }, as: :turbo_stream

    assert_response :success
    doc = Nokogiri::HTML::Document.parse(response.body)
    entry_row_stream = doc.css("turbo-stream[action='replace']").find { |s| s["target"] == dom_id(@entry) }
    assert entry_row_stream.present?, "Expected a turbo-stream replacing the entry row"
    assert_match(/grid-cols-12/, entry_row_stream.to_html)
  end

  test "turbo_stream update renders balance from explicit view_ctx/is_filtered params without referer" do
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => true, "transactions_compact" => true, "transactions_group_by_date" => false))

    patch trade_url(@entry), params: {
      view_ctx: "account",
      is_filtered: "0",
      entry: {
        currency: "USD",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 50,
          price: 25
        }
      }
    }, as: :turbo_stream

    assert_response :success
    assert_match(/w-30 shrink-0 justify-end/, turbo_stream_row_html(@entry),
      "unfiltered account context should render the running balance")
  end

  test "turbo_stream update hides balance for explicit filtered or global context" do
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => true, "transactions_compact" => true, "transactions_group_by_date" => false))

    patch trade_url(@entry), params: {
      view_ctx: "account",
      is_filtered: "1",
      entry: {
        currency: "USD",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 50,
          price: 25
        }
      }
    }, as: :turbo_stream

    assert_response :success
    assert_no_match(/w-30 shrink-0 justify-end/, turbo_stream_row_html(@entry))
    row_links = Nokogiri::HTML.fragment(turbo_stream_row_html(@entry)).css("a").map { |link| link["href"] }
    assert_includes row_links, entry_path(@entry, view_ctx: "account", is_filtered: true)

    patch trade_url(@entry), params: {
      view_ctx: "global",
      is_filtered: "0",
      entry: {
        currency: "USD",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 60,
          price: 25
        }
      }
    }, headers: { "Referer" => account_url(@entry.account) }, as: :turbo_stream

    assert_response :success
    assert_no_match(/w-30 shrink-0 justify-end/, turbo_stream_row_html(@entry),
      "explicit global context must win over an account referer")
  end

  test "trade show drawer renders explicit view_ctx/is_filtered hidden fields" do
    get trade_url(@entry, view_ctx: "account", is_filtered: "1")

    assert_response :success
    assert_select "input[type='hidden'][name='view_ctx'][value='account']", minimum: 1
    assert_select "input[type='hidden'][name='is_filtered'][value='1']", minimum: 1
    assert_select "input#view_ctx", count: 0
    assert_select "input#is_filtered", count: 0
  end

  test "compact trade row mobile subtitle has no orphan bullet" do
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => true, "transactions_compact" => true, "transactions_group_by_date" => false))

    patch trade_url(@entry), params: {
      view_ctx: "global",
      is_filtered: "0",
      entry: {
        currency: "USD",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 50,
          price: 25
        }
      }
    }, as: :turbo_stream

    assert_response :success
    doc = Nokogiri::HTML.fragment(turbo_stream_row_html(@entry))
    mobile_spans = doc.css("span[class*='compact-table:hidden']")
    assert mobile_spans.any?, "Expected a mobile-only subtitle span in the compact trade row"
    mobile_spans.each do |span|
      assert_no_match(/•/, span.text, "Orphan bullet in mobile trade subtitle")
    end
  end

  test "compact trade row supports whole-row click" do
    @user.update!(preferences: (@user.preferences || {}).merge("preview_features_enabled" => true, "transactions_compact" => true, "transactions_group_by_date" => false))

    patch trade_url(@entry), params: {
      view_ctx: "global",
      is_filtered: "0",
      entry: {
        currency: "USD",
        entryable_attributes: {
          id: @entry.entryable_id,
          qty: 50,
          price: 25
        }
      }
    }, as: :turbo_stream

    assert_response :success
    doc = Nokogiri::HTML.fragment(turbo_stream_row_html(@entry))
    row = doc.at_css("div[data-controller='clickable-row']")
    assert row.present?, "Expected the compact trade row to carry the clickable-row controller"
    assert row.at_css("a[data-clickable-row-target='link']").present?, "Expected the trade name link to be the clickable-row target"
  end

  test "choosing None on the quick edit badge clears the activity label" do
    @entry.trade.update!(investment_activity_label: "Buy")

    # Mimic the quick edit badge: None sends an empty string
    patch trade_url(@entry),
      params: {
        entry: {
          entryable_attributes: {
            id: @entry.entryable_id,
            investment_activity_label: ""
          }
        }
      }.to_json,
      headers: {
        "Content-Type" => "application/json",
        "Accept" => "text/vnd.turbo-stream.html"
      }

    assert_response :success
    assert_nil @entry.trade.reload.investment_activity_label
    assert @entry.trade.locked?(:investment_activity_label)
    assert @entry.reload.user_modified?
  end

  test "the drawer offers the lot choice only on a fifo sale" do
    account, buy, sale = lot_choice_account
    lot_select = "select[name='entry[entryable_attributes][lot_source_entry_id]']"

    get trade_url(sale)
    assert_select lot_select, count: 0

    account.update!(cost_basis_method: "fifo")
    get trade_url(sale)
    assert_select "#{lot_select} option[value='#{buy.id}']", count: 1

    get trade_url(buy)
    assert_select lot_select, count: 0
  end

  test "naming a lot on a sale saves it and restates the account" do
    account, buy, sale = lot_choice_account(method: "fifo")

    patch trade_url(sale), params: { entry: { entryable_attributes: { id: sale.entryable_id, lot_source_entry_id: buy.id } } }

    assert_redirected_to account_url(account)
    assert_enqueued_with job: SyncJob
    assert_equal buy.id, sale.trade.reload.lot_source_entry_id
  end

  test "naming another account's lot on a sale is refused" do
    _account, _buy, sale = lot_choice_account(method: "fifo")
    other = families(:empty).accounts.create!(name: "Other", balance: 0, currency: "USD", accountable: Investment.new, cost_basis_method: "fifo")
    theirs = create_trade(sale.trade.security, account: other, qty: 5, price: 10, date: 3.days.ago.to_date)

    patch trade_url(sale), params: { entry: { entryable_attributes: { id: sale.entryable_id, lot_source_entry_id: theirs.id } } }

    assert_response :unprocessable_entity
    assert_nil sale.trade.reload.lot_source_entry_id
  end

  # we-promise/sure#4226: a deposit with no "from" account books a standalone
  # inflow on the investment account, which must resolve its pledge.
  test "an unlinked deposit resolves the account's open transfer pledge" do
    investment = accounts(:investment)
    pledge = open_transfer_pledge(investment, amount: 250)

    post trades_url(account_id: investment.id), params: {
      model: { type: "deposit", date: Date.current, amount: 250, currency: "USD" }
    }

    entry = investment.entries.order(:created_at).last
    assert_equal entry.transaction.id, pledge.reload.matched_transaction_id
  end

  test "an unlinked withdrawal leaves the pledge open" do
    investment = accounts(:investment)
    pledge = open_transfer_pledge(investment, amount: 250)

    post trades_url(account_id: investment.id), params: {
      model: { type: "withdrawal", date: Date.current, amount: 250, currency: "USD" }
    }

    assert_equal "open", pledge.reload.status
  end

  private
    # Extracts the entry-row turbo-stream's inner HTML from an update response,
    # so compact-row rendering (e.g. the running-balance column) can be asserted.
    def turbo_stream_row_html(entry)
      doc = Nokogiri::HTML::Document.parse(response.body)
      stream = doc.css("turbo-stream[action='replace']").find { |s| s["target"] == dom_id(entry) }
      assert stream.present?, "Expected a turbo-stream replacing the entry row"
      stream.to_html
    end

    def lot_choice_account(method: "average")
      account = accounts(:investment)
      account.update!(cost_basis_method: method)
      security = Security.create!(ticker: "LOTN", name: "LOTN")
      buy = create_trade(security, account: account, qty: 40, price: 20, date: 3.days.ago.to_date)
      sale = create_trade(security, account: account, qty: -10, price: 25, date: 1.day.ago.to_date)
      [ account, buy, sale ]
    end

    # family_member gets the investment account with full control; fixtures
    # already share depository with full control and credit_card read-only,
    # and leave connected private to family_admin.
    def sign_in_as_member_with_writable_investment
      @investment = accounts(:investment)
      @investment.account_shares.create!(user: users(:family_member), permission: "full_control")
      sign_in users(:family_member)
    end
end
