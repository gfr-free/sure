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

  # Every current and future budget this user may edit, oldest first so each
  # month reads the carry the one before it just produced.
  def self.refresh_for!(family, user:)
    current_start, _ = Budget.period_for(Date.current, family: family)

    family.budgets
      .where(user_id: Budget.visible_owner_ids(user))
      .where("start_date >= ?", current_start)
      .order(:start_date)
      .each do |budget|
        budget.current_user = user
        # A category created since the month was last opened has no line yet,
        # and the share needs one to land in.
        budget.sync_budget_categories
        next unless new(budget, user: user).apply!

        Budget::RolloverCalculator.new(family: family, user: budget.user).recompute!
      end
  end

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
    shares = shares_by_category(all_lines)
    lines = all_lines.select do |line|
      line.save_up_amount.to_d.nonzero? || shares.key?(line.category_id)
    end

    lines.count { |line| write_share!(line, shares.fetch(line.category_id, 0).to_d) }.positive?
  end

  private
    attr_reader :budget, :user

    def save_up_in_play?
      budget.family.recurring_transactions.where(save_up: true).exists? ||
        budget.budget_categories.where.not(save_up_amount: 0).exists?
    end

    def current_period_start
      Budget.period_for(Date.current, family: budget.family).first
    end

    # category_id => this month's share. Several save-up bills on one category
    # split what it already saved by due date: the bill due first counts the
    # saved money first, the next one only what is left of it.
    def shares_by_category(all_lines)
      lines = all_lines.index_by(&:category_id)

      save_up_plans.group_by { |plan| plan.series.category_id }.each_with_object({}) do |(category_id, plans), shares|
        line = lines[category_id]
        next if line.nil?

        saved = line.rolled_over_amount.to_d
        total = plans.sort_by(&:due_on).sum do |plan|
          target = plan.target_in(budget.currency)
          next 0 if target.nil?

          counted = [ saved, target.amount ].min
          saved -= counted
          plan.monthly_share(budget, saved: counted) || 0
        end

        shares[category_id] = total if total.positive?
      end
    end

    # Bills the person can see. A personal budget only counts bills paid from
    # its owner's accounts, the same accounts its spending is measured on.
    def save_up_plans
      scope = budget.family.recurring_transactions
        .active
        .where(save_up: true)
        .accessible_by(user)
        .includes(:recurrence_rules, :recurring_occurrences)

      if budget.user_id.present?
        scope = scope.where(account_id: budget.family.accounts.where(owner_id: budget.user_id).select(:id))
      end

      scope.map { |series| RecurringTransaction::SaveUp.new(series) }.select(&:eligible?)
    end

    def write_share!(line, new_share)
      changed = false

      BudgetCategory.transaction do
        line.lock!
        old_share = line.save_up_amount.to_d
        turn_on_rollover = new_share.positive? && !line.rollover_enabled?
        next if old_share == new_share && !turn_on_rollover

        allocation = [ (line[:budgeted_spending] || 0).to_d - old_share + new_share, 0 ].max
        line.update_budgeted_spending!(allocation) if allocation != (line[:budgeted_spending] || 0).to_d

        line.update!(save_up_amount: new_share)
        if turn_on_rollover
          line.update!(rollover_enabled: true)
          line.propagate_rollover_choice_forward!
        end

        changed = true
      end

      changed
    end
end
