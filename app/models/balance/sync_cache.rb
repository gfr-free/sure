class Balance::SyncCache
  # start_date skips entries before it; only safe when the caller seeds balances from a persisted prior day.
  #
  # `report_missing_rates: false` is for read paths. A page render must not
  # write diagnostics for data the next sync will inspect anyway.
  def initialize(account, start_date: nil, report_missing_rates: true)
    @account = account
    @start_date = start_date
    @report_missing_rates = report_missing_rates
    @unconvertible_entry_count = 0
    @unconvertible_holding_count = 0
  end

  # How many entries were left out of the balance calculation because no exchange rate was
  # available to convert them into the account's currency. Populated once `converted_entries`
  # has run; zero on a healthy sync.
  def unconvertible_entry_count
    entries_by_date
    @unconvertible_entry_count
  end

  # How many holdings were counted at a 1:1 rate because no exchange rate was stored at
  # all, overstating or understating the holdings total by the FX gap. A holding
  # converted at the nearest stored rate is not counted here. Populated once `holdings_value_by_date`
  # has run; zero on a healthy sync.
  def unconvertible_holding_count
    holdings_value_by_date
    @unconvertible_holding_count
  end

  # Every entry the calculation uses: settled, without split parents or
  # future-dated ones, and converted into the account's currency.
  def entries
    converted_entries
  end

  def get_valuation(date)
    entries_by_date[date]&.find { |e| e.valuation? }
  end

  def get_holdings_value(date)
    holdings_value_by_date[date] || 0
  end

  # True when that date's holdings value counted a holding at 1:1, so the
  # balance built from it is wrong by the FX gap: converted here for want of a
  # rate (see #holdings_value_by_date), or priced so by the holdings calculator
  # (Holding::PortfolioCache#price_at_parity?), which stores it in the
  # account's currency and marks the row. A zero-amount row, such as a
  # sold-out position the calculator still prices, misstates nothing.
  def holdings_valued_at_parity?(date)
    holdings_valuation.parity_dates.include?(date)
  end

  # True when that date's holdings value counted a holding at the nearest
  # stored rate because none was stored close to the day: converted so here,
  # or priced so by the holdings calculator
  # (Holding::PortfolioCache#price_at_approximate_rate?). Closer than 1:1,
  # but still not the day's own rate.
  def holdings_valued_at_approximate_rate?(date)
    holdings_valuation.approximate_rate_dates.include?(date)
  end

  def get_entries(date)
    entries_by_date[date]&.select { |e| e.transaction? || e.trade? } || []
  end

  # Every entry converted to the account currency, in date order.
  def entries
    converted_entries
  end

  # One replay per loan per cache, so a calculator that asks twice does not
  # walk the ledger twice.
  def loan_principal_payments(loan)
    @loan_principal_payments ||= {}
    @loan_principal_payments[loan.id] ||= Loan::PrincipalPayments.for(loan, entries: entries)
  end

  private
    attr_reader :account

    def entries_by_date
      @entries_by_date ||= converted_entries.group_by(&:date)
    end

    HoldingsValuation = Data.define(:totals, :parity_dates, :approximate_rate_dates)

    def holdings_value_by_date
      holdings_valuation.totals
    end

    def holdings_valuation
      @holdings_valuation ||= begin
        missing_rate_pairs = []
        parity_dates = Set.new
        approximate_rate_dates = Set.new
        approximate_rate_pairs = []
        priced_at_parity_count = 0
        approximate_rate_count = 0
        priced_at_approximate_rate_count = 0

        totals = account.holdings.each_with_object(Hash.new(0)) do |h, acc|
          begin
            converted = Money.new(h.amount, h.currency).exchange_to(account.currency, date: h.date).amount
          rescue Money::ConversionError => error
            # No rate close by: take the nearest stored one, however far, as
            # ExchangeRate.rate_sql does, and mark the date as valued at an
            # approximate rate; ExchangeRate::BalanceRefresh resyncs the account
            # once the day's rate arrives. Only with no stored rate at all fall
            # back to 1:1, which misstates the holding by the FX gap. Excluding
            # it instead would be worse here:
            # `BaseCalculator#derive_cash_balance_on_date_from_total` derives cash
            # as `total_balance - holdings_value`, so a dropped holding reappears
            # as phantom cash. Report it rather than silently accepting the wrong number.
            rate = nearest_stored_rate(error.from_currency, error.to_currency, h.date)
            if rate
              converted = h.amount * rate
              approximate_rate_count += 1
              approximate_rate_dates << h.date unless h.amount.zero?
              approximate_rate_pairs |= [ [ error.from_currency, error.to_currency ] ]
            else
              converted = h.amount
              @unconvertible_holding_count += 1
              parity_dates << h.date unless h.amount.zero?
              missing_rate_pairs |= [ [ error.from_currency, error.to_currency ] ]
            end
          end
          if h.price_at_parity
            priced_at_parity_count += 1
            parity_dates << h.date unless h.amount.zero?
          end
          if h.price_at_approximate_rate
            priced_at_approximate_rate_count += 1
            approximate_rate_dates << h.date unless h.amount.zero?
          end
          acc[h.date] += converted
        end

        # A row the holdings calculator priced at 1:1 is already in the account's
        # currency, so its pair is not known here; it is counted beside the rest.
        at_parity_count = @unconvertible_holding_count + priced_at_parity_count
        if at_parity_count.positive?
          report_missing_rates(
            message: "Valued #{at_parity_count} #{"holding".pluralize(at_parity_count)} at a 1:1 rate: no exchange rate available",
            counts: { unconvertible_holding_count: @unconvertible_holding_count, priced_at_parity_holding_count: priced_at_parity_count },
            missing_rate_pairs: missing_rate_pairs
          )
        end

        # Not a missing rate, but the provider still had none for these days,
        # which support may need to see; logged below the warning level.
        if (approximate_rate_count + priced_at_approximate_rate_count).positive?
          total = approximate_rate_count + priced_at_approximate_rate_count
          report_missing_rates(
            level: "info",
            message: "Valued #{total} #{"holding".pluralize(total)} at the nearest stored exchange rate: none stored for their date",
            counts: { approximate_rate_holding_count: approximate_rate_count, priced_at_approximate_rate_holding_count: priced_at_approximate_rate_count },
            missing_rate_pairs: approximate_rate_pairs
          )
        end

        HoldingsValuation.new(totals: totals, parity_dates: parity_dates, approximate_rate_dates: approximate_rate_dates)
      end
    end

    def nearest_stored_rate(from, to, date)
      @nearest_stored_rates ||= {}
      @nearest_stored_rates.fetch([ from, to, date ]) do |key|
        @nearest_stored_rates[key] = ExchangeRate.find_stored_rate(from: from, to: to, date: date)&.rate
      end
    end

    def converted_entries
      # Scheduled (future-dated) entries are excluded from balance calculations
      # entirely -- they must not affect the account's current balance until
      # their date arrives. A daily sync naturally picks them up once "today"
      # reaches their date (see Entry#scheduled?).
      @converted_entries ||= begin
        missing_rate_pairs = []

        converted = entries_scope.to_a.filter_map do |e|
          custom_rate = e.entryable.exchange_rate if e.entryable.respond_to?(:exchange_rate)

          # Use Money#exchange_to with custom rate if available, standard lookup otherwise.
          # Mutate the entry in place rather than dup'ing — these instances are scoped to
          # this sync-cache only and never persisted, so avoiding the dup eliminates a
          # large amount of ActiveModel::Attribute allocations during sync.
          # to_a materializes independent instances; no AR identity map is active during sync,
          # so callers holding a reference to the same association will never see these mutations.
          begin
            new_amount = e.amount_money.exchange_to(
              account.currency,
              date: e.date,
              custom_rate: custom_rate
            ).amount
          rescue Money::ConversionError => error
            # Drop the entry instead of converting it at a made-up rate. A 1:1 fallback here
            # would silently misstate the balance by the size of the FX gap (see #1143), and
            # raising would abandon the whole account's balances over a single entry.
            @unconvertible_entry_count += 1
            missing_rate_pairs |= [ [ error.from_currency, error.to_currency ] ]
            next
          end

          e.amount = new_amount
          e.currency = account.currency
          e
        end

        if @unconvertible_entry_count.positive?
          report_missing_rates(
            message: "Excluded #{@unconvertible_entry_count} #{"entry".pluralize(@unconvertible_entry_count)} from balance calculation: no exchange rate available",
            counts: { unconvertible_entry_count: @unconvertible_entry_count },
            missing_rate_pairs: missing_rate_pairs
          )
        end

        converted
      end
    end

    def entries_scope
      scope = account.entries.excluding_pending.excluding_split_parents.where(date: ..Date.current).includes(:entryable).order(:date)
      @start_date ? scope.where(date: @start_date..) : scope
    end

    def report_missing_rates(message:, counts:, missing_rate_pairs:, level: "warn")
      return unless @report_missing_rates

      DebugLogEntry.capture(
        category: "sync",
        level: level,
        source: "Balance::SyncCache",
        message: message,
        account: account,
        family: account.family,
        provider_key: exchange_rate_provider_key,
        metadata: {
          account_currency: account.currency,
          missing_rate_pairs: missing_rate_pairs.map { |from, to| "#{from}->#{to}" }
        }.merge(counts)
      )
    end

    # Which FX backend was in use when the rate came up missing, so support can filter
    # these entries by provider. `ExchangeRate.provider_name` raises on an unrecognized
    # configuration — diagnostics must never fail the sync.
    def exchange_rate_provider_key
      ExchangeRate.provider_name
    rescue StandardError
      nil
    end
end
