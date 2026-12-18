# Writes the monthly share of every save-up bill (RecurringTransaction#save_up)
# into the budget line of the bill's category, and switches rollover on there so
# the money stays until the bill falls due.
#
# Sure only ever moves its own share. `budget_categories.save_up_amount` remembers
# what it added last time, so a new share replaces the old one and whatever the
# user budgeted on top of it stays as it is.
#
# Past months are never rewritten: they are history, and their carry already
# reached the months after them.
class Budget::SaveUpAllocator
  def initialize(budget, user:)
    @budget = budget
    @user = user
  end

  # Every current and future budget this user may edit.
  def self.refresh_for!(family, user:)
    budgets = upcoming_budgets(family)
      .where(user_id: Budget.visible_owner_ids(user))
      .select { |budget| budget.editable_by?(user) }

    refresh_budgets!(family, budgets) { user }
  end

  # Every current and future budget of the family, for SaveUpRefreshJob. The
  # share does not depend on who reads the month, so a personal budget is
  # worked on as its owner and a household one as any member.
  def self.refresh_all!(family)
    member = family.users.order(:created_at).first
    return if member.nil?

    refresh_budgets!(family, upcoming_budgets(family).to_a) { |budget| budget.user || member }
  end

  # Oldest first, so each month reads the carry the one before it just
  # produced.
  def self.upcoming_budgets(family)
    current_start, _ = Budget.period_for(Date.current, family: family)
    family.budgets.where("start_date >= ?", current_start).order(:start_date)
  end

  def self.refresh_budgets!(family, budgets)
    # Spending since the carry was last stored changes what each month has
    # saved, so the chain is brought up to date before the first share is
    # read, not only after a share changed.
    budgets.map(&:user).uniq.each do |owner|
      Budget::RolloverCalculator.new(family: family, user: owner).recompute!
    end

    budgets.each do |budget|
      acting_user = yield(budget)
      budget.current_user = acting_user
      # A category created since the month was last opened has no line yet,
      # and the share needs one to land in.
      budget.sync_budget_categories
      next unless new(budget, user: acting_user).apply!

      Budget::RolloverCalculator.new(family: family, user: budget.user).recompute!
    end
  end
  private_class_method :upcoming_budgets, :refresh_budgets!

  # true when a line changed, so the caller knows the rollover chain needs
  # recomputing.
  def apply!
    return false if user.nil?
    return false if budget.start_date < current_period_start
    return false unless budget.editable_by?(user)
    # Every budget page load comes through here; families that never saved up
    # for a bill pay two indexed lookups and nothing else.
    return false unless save_up_in_play?

    # Reloaded: the caller usually just recomputed the rollover chain, which
    # writes the carry with upsert_all behind any loaded association.
    all_lines = budget.budget_categories.reload.to_a
    plan = plan_for(all_lines)
    lines = all_lines.select do |line|
      line.save_up_amount.to_d.nonzero? || plan.saving.include?(line.category_id)
    end
    # A category whose bill has no exchange rate keeps the share it had: a
    # missing rate is no reason to stop saving.
    lines.reject! { |line| plan.unpriced.include?(line.category_id) }

    lines.count do |line|
      write_share!(line, plan.shares.fetch(line.category_id, 0).to_d, saving: plan.saving.include?(line.category_id))
    end.positive?
  end

  # The share this budget month holds for one bill, computed the way apply!
  # writes it, without writing anything. nil when the bill is not funded
  # through this budget.
  def share_for_series(series)
    return nil if budget.start_date < current_period_start
    return nil if share_kept_for?(series)

    display_plan.by_series[series.id]
  end

  # true when the bill's category keeps the share it had because a bill in
  # it has no exchange rate: a share worked out now never reached the line.
  def share_kept_for?(series)
    return false if budget.start_date < current_period_start

    display_plan.unpriced.include?(series.category_id)
  end

  private
    attr_reader :budget, :user

    def display_plan
      @display_plan ||= plan_for(display_lines)
    end

    # A month that does not exist yet (Budget.preview) has no lines; the ones
    # find_or_bootstrap would create stand in, with the rollover flags they
    # would inherit.
    def display_lines
      return budget.budget_categories.to_a if budget.persisted?

      categories = budget.family.categories.to_a
      flags = budget.inherited_rollover_flags(categories.map(&:id))
      categories.map do |category|
        rollover_enabled, rollover_opted_out = flags.fetch(category.id, [ false, false ])
        BudgetCategory.new(
          category: category,
          currency: budget.currency,
          budgeted_spending: 0,
          rollover_enabled: rollover_enabled,
          rollover_opted_out: rollover_opted_out
        )
      end
    end

    # What a line counts as already saved. A month that is set up holds its
    # carry. One that is not set up yet takes no part in the rollover chain,
    # but gets the carry of the last set-up month once it is, so that carry is
    # worked out here without writing it: the share must not change just
    # because the user sets the month up.
    def saved_for(line)
      return line.rolled_over_amount.to_d if budget.persisted? && budget.initialized?
      # Without rollover nothing arrives, and the allocator only switches it
      # on where the user did not switch it off.
      return 0 if !line.rollover_enabled? && line.rollover_opted_out?

      amount, currency = projected_carry[line.category_id]
      return 0 if amount.nil? || currency != line.currency

      amount.to_d
    end

    def projected_carry
      @projected_carry ||= Budget::RolloverCalculator.new(family: budget.family, user: budget.user).carry_into(budget.start_date)
    end

    def save_up_in_play?
      budget.family.recurring_transactions.where(save_up: true).exists? ||
        budget.budget_categories.where.not(save_up_amount: 0).exists?
    end

    def current_period_start
      Budget.period_for(Date.current, family: budget.family).first
    end

    Plan = Data.define(:shares, :by_series, :unpriced, :saving)

    # shares: category_id => this month's share; by_series: the part of it
    # each bill accounts for; unpriced: categories with a bill that has no
    # exchange rate into the budget currency; saving: categories with a bill
    # still to save for, whose money has to roll over even in a month whose
    # carry already covers it (share 0).
    #
    # Several save-up bills on one category split what it already saved by
    # due date: the bill due first counts the saved money first, the next one
    # only what is left of it.
    def plan_for(all_lines)
      lines = all_lines.index_by(&:category_id)
      shares = {}
      by_series = {}
      unpriced = Set.new
      saving = Set.new
      period_start = budget.start_date

      save_up_plans.group_by { |plan| plan.series.category_id }.each do |category_id, plans|
        line = lines[category_id]
        next if line.nil?

        saved = saved_for(line)
        due_plans = plans.select { |plan| plan.due_on_for(period_start) }
        saving << category_id if due_plans.any?
        total = due_plans.sort_by { |plan| plan.due_on_for(period_start) }.sum do |plan|
          target = plan.target_for(period_start, budget.currency)
          if target.nil?
            unpriced << category_id
            next 0
          end

          counted = [ saved, target.amount ].min
          saved -= counted
          share = plan.share_for(currency: budget.currency, period_start: period_start, family: budget.family, saved: counted) || 0
          by_series[plan.series.id] = share
          share
        end

        shares[category_id] = total if total.positive?
      end

      Plan.new(shares: shares, by_series: by_series, unpriced: unpriced, saving: saving)
    end

    # The bills this budget measures. A household budget counts the
    # family's reported accounts, a personal one its owner's reported accounts, the
    # same accounts its spending is measured on, so every member who opens
    # the month sees the same shares. Bills without an account count for the
    # household only.
    def save_up_plans
      accounts = if budget.user_id.present?
        budget.family.accounts.where(owner_id: budget.user_id).included_in_reports
      else
        budget.family.accounts.included_in_reports
      end

      scope = budget.family.recurring_transactions
        .active
        .where(save_up: true)
        .within_accounts(accounts)
        .includes(:recurrence_rules, :recurring_occurrences, :recurring_price_changes)
      scope = scope.where.not(account_id: nil) if budget.user_id.present?

      scope.map { |series| RecurringTransaction::SaveUp.new(series) }.select(&:eligible?)
    end

    def write_share!(line, new_share, saving:)
      changed = false

      BudgetCategory.transaction do
        line.lock!
        old_share = line.save_up_amount.to_d
        # A user who switched rollover off on this line keeps that choice
        # (BudgetCategory#choose_rollover!).
        turn_on_rollover = saving && !line.rollover_enabled? && !line.rollover_opted_out?
        next if old_share == new_share && !turn_on_rollover

        # The part the user planned freely stays; only Sure's share is swapped.
        # Same rule as BudgetCategory#movable_allocation and its validation.
        current = (line[:budgeted_spending] || 0).to_d
        allocation = [ current - old_share, 0 ].max + new_share
        line.update_budgeted_spending!(allocation, save_up_amount: new_share)
        if turn_on_rollover
          line.update!(rollover_enabled: true)
          line.propagate_rollover_choice_forward!
        end

        changed = true
      end

      changed
    end
end
