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
    # Cadences rarer than monthly. Anything the picker cannot express reads
    # back as custom and is left out: its rhythm is not known well enough to
    # spread a bill over it.
    RARE_PRESETS = %w[once quarterly semiannual annual].freeze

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

      rare_cadence?(series)
    end

    # Read from the rules the form is about to save, so a cadence changed in
    # the same request is the one that counts.
    def self.rare_cadence?(series)
      found = FrequencyPreset.detect(series)
      return true if RARE_PRESETS.include?(found.key)
      return false unless found.key == FrequencyPreset::INTERVAL

      case found.interval_unit
      when "yearly" then true
      when "monthly" then found.interval.to_i >= 2
      else false
      end
    end

    def eligible?
      self.class.eligible?(series)
    end

    # The payment the budget month starting at `period_start` saves for.
    #
    # An open payment due before that month is overdue and is funded now. A
    # payment that falls in that month stays its target for the whole month,
    # paid or not, because the month's budget is where its spending lands. A
    # later payment already closed (paid early, skipped) needs nothing more,
    # so the one after it counts. nil once the bill has no payment left.
    def due_on_for(period_start)
      @due_on_for ||= {}
      return @due_on_for[period_start] if @due_on_for.key?(period_start)

      @due_on_for[period_start] = find_due_on(period_start)
    end

    def overdue_for?(period_start)
      due = due_on_for(period_start)
      due.present? && due < period_start
    end

    # What that payment is expected to cost, in the bill's currency: the price
    # set on its stored occurrence, else the bill's price on that date.
    def target_money_for(period_start)
      due = due_on_for(period_start)
      return nil if due.nil?

      occurrence = occurrence_due_on(due)
      amount = occurrence ? occurrence.resolved_expected_amount : series.amount_on(due)
      Money.new(amount.to_d.abs, series.currency)
    end

    # nil when no rate into the budget currency exists: a guessed amount would
    # put a wrong number into the user's plan.
    def target_for(period_start, currency)
      target_money_for(period_start)&.exchange_to(currency)
    rescue Money::ConversionError
      nil
    end

    # Budget months from `period_start` through the month the payment falls
    # due in, both included. An overdue payment has this month only.
    def months_left_from(period_start, family:)
      due = due_on_for(period_start)
      return 0 if due.nil?
      return 1 if due < period_start

      due_start, _ = Budget.period_for(due, family: family)
      (due_start.year * 12 + due_start.month) - (period_start.year * 12 + period_start.month) + 1
    end

    # The share for one budget month, given what is already saved for this
    # bill. nil when that month has nothing to fund for it or no exchange
    # rate is known.
    def share_for(currency:, period_start:, family:, saved:)
      target = target_for(period_start, currency)
      return nil if target.nil?

      months = months_left_from(period_start, family: family)
      return nil unless months.positive?

      missing = [ target.amount - saved.to_d, 0 ].max
      # Rounded up in the budget currency's own unit (no decimals for JPY), so
      # the budget line holds a value its form shows and saves unchanged.
      (missing / months).ceil(Money::Currency.new(currency).default_precision)
    end

    Status = Data.define(:due_on, :overdue, :target, :months_left, :share)

    # What the bill's drawer states for this month. The share is the one the
    # budget the user would open now holds for this bill, read through the
    # same allocator that writes it. nil when the bill does not qualify, has
    # no payment left, or its amount cannot be converted.
    def status_for(user)
      return nil unless eligible?

      family = series.family
      budget = Budget.find_existing(family, start_date: Date.current, user: user)
      currency = budget&.currency || family.currency
      period_start = budget&.start_date || Budget.period_for(Date.current, family: family).first

      due = due_on_for(period_start)
      return nil if due.nil?

      target = target_for(period_start, currency)
      return nil if target.nil?

      share = if budget
        Budget::SaveUpAllocator.new(budget, user: user).share_for_series(series)
      else
        share_for(currency: currency, period_start: period_start, family: family, saved: 0)
      end

      Status.new(
        due_on: due,
        overdue: due < period_start,
        target: target,
        months_left: months_left_from(period_start, family: family),
        share: share && Money.new(share, currency)
      )
    end

    private
      # How many later cycles to look past when the ones after this month are
      # already closed. Paying more than a couple of cycles ahead is rare, and
      # each step walks the schedule.
      CLOSED_CYCLES_TO_SKIP = 3

      def find_due_on(period_start)
        open = series.next_open_occurrence
        open_on = open&.effective_due_on
        return open_on if open_on && open_on < period_start

        candidate = series.schedule.first_occurrence_after(period_start - 1)
        CLOSED_CYCLES_TO_SKIP.times do
          break if candidate.nil?

          occurrence = occurrence_on_schedule(candidate)
          break if occurrence.nil? || occurrence.scheduled?
          break unless Budget.period_for(candidate, family: series.family).first > period_start

          candidate = series.schedule.first_occurrence_after(candidate)
        end

        # A snoozed payment counts on the day it was moved to.
        candidate_occurrence = candidate && occurrence_on_schedule(candidate)
        candidate = candidate_occurrence.effective_due_on if candidate_occurrence&.scheduled?

        [ candidate, open_on ].compact.min
      end

      def occurrences
        @occurrences ||= series.recurring_occurrences.to_a
      end

      def occurrence_on_schedule(date)
        occurrences.find { |occurrence| occurrence.original_due_on == date || occurrence.due_on == date }
      end

      def occurrence_due_on(date)
        occurrences.find { |occurrence| occurrence.effective_due_on == date } || occurrence_on_schedule(date)
      end
  end
end
