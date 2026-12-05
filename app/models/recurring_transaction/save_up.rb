class RecurringTransaction
  # Saving up for a bill that comes less often than once a month (a yearly
  # insurance, a one-off bill months away) through the budget the family
  # already has: the bill's category gets a monthly share and keeps its
  # unspent money with rollover, so the money is there when the bill lands.
  #
  # The monthly share is "fill up to", not "set aside a fixed amount": what
  # is still missing divided by the budget months left until the due month,
  # that month included. A month funded short raises the share of the months
  # after it instead of leaving the bill underfunded.
  class SaveUp
    attr_reader :series

    def initialize(series)
      @series = series
    end

    # Monthly bills need no saving up, income and transfers are not spending,
    # and without a category there is no budget line to fund.
    def self.eligible?(series)
      return false unless series.active?
      return false if series.transfer? || series.typed_income?
      return false unless series.amount.to_d.positive?
      return false if series.category_id.blank?

      series.one_off? || series.schedule.occurrences_per_year < 12
    end

    def eligible?
      self.class.eligible?(series)
    end

    def due_on
      @due_on ||= series.next_due_date
    end

    # What the next payment is expected to cost, in the bill's currency. Read
    # from the open occurrence when one is stored for that date, so a price
    # set on that cycle counts; otherwise the bill's current amount.
    def target_money
      @target_money ||= begin
        occurrence = series.next_open_occurrence
        if occurrence && occurrence.effective_due_on == due_on
          Money.new(occurrence.resolved_expected_amount.abs, series.currency)
        else
          Money.new(series.amount.abs, series.currency)
        end
      end
    end

    # nil when no rate into the budget currency exists: a guessed amount would
    # put a wrong number into the user's plan.
    def target_in(currency)
      target_money.exchange_to(currency)
    rescue Money::ConversionError
      nil
    end

    # Budget months from `period_start` through the month the bill falls due
    # in, both included. 0 once the due month lies before that period.
    def months_left_from(period_start, family:)
      due_start, _ = Budget.period_for(due_on, family: family)
      months = (due_start.year * 12 + due_start.month) - (period_start.year * 12 + period_start.month) + 1
      [ months, 0 ].max
    end

    # The share for one budget month, given what is already saved for this
    # bill (the carry its budget line brought in). nil when that month has
    # nothing to fund for it.
    def monthly_share(budget, saved:)
      share_for(currency: budget.currency, period_start: budget.start_date, family: budget.family, saved: saved)
    end

    Status = Data.define(:due_on, :target, :months_left, :share)

    # What the bill's drawer states for this month, read from the budget the
    # user would open now. Without one yet the month starts from nothing saved.
    # nil when the bill does not qualify or its amount cannot be converted.
    def status_for(user)
      return nil unless eligible?

      family = series.family
      budget = Budget.find_existing(family, start_date: Date.current, user: user)
      currency = budget&.currency || family.currency
      period_start = budget&.start_date || Budget.period_for(Date.current, family: family).first
      target = target_in(currency)
      return nil if target.nil?

      saved = budget&.budget_categories&.find { |line| line.category_id == series.category_id }&.rolled_over_amount || 0
      share = share_for(currency: currency, period_start: period_start, family: family, saved: [ saved.to_d, target.amount ].min)

      Status.new(
        due_on: due_on,
        target: target,
        months_left: months_left_from(period_start, family: family),
        share: share && Money.new(share, currency)
      )
    end

    private
      def share_for(currency:, period_start:, family:, saved:)
        target = target_in(currency)
        return nil if target.nil?

        months = months_left_from(period_start, family: family)
        return nil if months.zero?

        missing = [ target.amount - saved.to_d, 0 ].max
        (missing / months).ceil(2)
      end
  end
end
