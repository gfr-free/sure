Balance::BalanceData = Struct.new(
  :account, :date, :currency, :balance, :cash_balance,
  :start_cash_balance, :start_non_cash_balance,
  :cash_inflows, :cash_outflows,
  :non_cash_inflows, :non_cash_outflows,
  :cash_adjustments, :non_cash_adjustments,
  :net_market_flows, :flows_factor,
  :holdings_valued_at_parity, :holdings_valued_at_approximate_rate,
  keyword_init: true
) do
  # False unless the calculator says a holding was valued at 1:1, or at the
  # nearest stored rate for want of the day's own.
  def initialize(holdings_valued_at_parity: false, holdings_valued_at_approximate_rate: false, **attributes)
    super
  end
end
