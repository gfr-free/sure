# Brings the deposits a provider labelled "Contribution" on an investment or
# crypto account in line with the account's transfers_count_as_contribution,
# the way Account::ProviderImportAdapter books them on import: an
# investment_contribution with the Investment Contributions category while it
# is on, a plain funds_movement while it is off.
#
# Legs of a confirmed transfer follow their transfer instead
# (Transfer::InvestmentKindReconciler). Excluded entries, transactions with a
# locked kind and labels a rule or the user set are left alone, so a kind the
# user chose stays and a rule's label does not turn into a contribution.
class Account::ProviderContributionReconciler
  LABEL = "Contribution".freeze

  def initialize(account)
    @account = account
  end

  def run
    return 0 unless account.supports_contribution_default?

    expected = account.transfers_count_as_contribution? ? "investment_contribution" : "funds_movement"
    current = expected == "investment_contribution" ? "funds_movement" : "investment_contribution"

    changed = 0
    candidates(current).find_each do |transaction|
      next unless repairable?(transaction)

      repair!(transaction, expected)
      changed += 1
    end
    changed
  end

  private
    attr_reader :account

    def candidates(kind)
      Transaction
        .joins(:entry)
        .where(entries: { account_id: account.id, excluded: false })
        .where(kind: kind, investment_activity_label: LABEL)
        .where.not(id: confirmed_transfers.select(:inflow_transaction_id))
        .where.not(id: confirmed_transfers.select(:outflow_transaction_id))
        .where.not(id: rule_labelled_ids)
        .includes(:entry)
    end

    def confirmed_transfers
      Transfer.confirmed
    end

    def rule_labelled_ids
      DataEnrichment
        .where(enrichable_type: "Transaction", source: "rule", attribute_name: "investment_activity_label")
        .select(:enrichable_id)
    end

    def repairable?(transaction)
      !transaction.locked?(:kind) && !transaction.locked?(:investment_activity_label)
    end

    # Saved with callbacks, so a leg that becomes a plain transfer loses the
    # Investment Contributions category (Transaction#drop_stale_contribution_category).
    def repair!(transaction, kind)
      attrs = { kind: kind }
      if kind == "investment_contribution" && transaction.category_id.nil?
        attrs[:category] = account.family.investment_contributions_category
      end

      Transaction.transaction do
        transaction.update!(attrs)
        # Report and transaction-list caches are keyed on entries' updated_at.
        transaction.entry.update_columns(updated_at: Time.current)
      end
    end
end
