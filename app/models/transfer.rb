class Transfer < ApplicationRecord
  belongs_to :inflow_transaction, class_name: "Transaction", inverse_of: :transfer_as_inflow
  belongs_to :outflow_transaction, class_name: "Transaction", inverse_of: :transfer_as_outflow

  has_many :fee_transactions, class_name: "Transaction", dependent: :destroy

  attr_accessor :source_fee_amount, :destination_fee_amount, :tag_ids

  enum :status, { pending: "pending", confirmed: "confirmed" }

  # DataEnrichment source for the kind and category a confirmed match assigns.
  MATCH_ENRICHMENT_SOURCE = "transfer_match"

  validates :inflow_transaction_id, uniqueness: true
  validates :outflow_transaction_id, uniqueness: true

  validate :transfer_has_different_accounts
  validate :transfer_has_opposite_amounts
  validate :transfer_within_date_range
  validate :transfer_has_same_family

  # Runs on every destroy, including the cascade when one leg's transaction
  # (or its entry) is deleted, so the surviving leg never keeps a transfer kind
  # without a transfer.
  before_destroy :release_transactions
  # A leg on a person's clearing account only exists for this transfer, so
  # removing the transfer (by "Remove transfer", deleting the bank entry or
  # its account, or re-splitting) removes that leg too.
  before_destroy :remember_clearing_legs
  after_destroy :destroy_clearing_legs
  after_destroy_commit :sync_clearing_accounts
  # Declared ahead of lock_row, so it runs after the lock and before
  # dependent: :destroy deletes the fees.
  before_destroy :remember_fee_entries, prepend: true
  # Destroying locks this row before the fee transactions and the legs, the
  # order confirm! and Entry#unsplit! take them in, so an unlink and a confirm
  # or unsplit do not deadlock each other.
  before_destroy :lock_row, prepend: true
  # The fees go with the transfer, so the balances that held them are stale
  # until their accounts sync again.
  after_destroy_commit :sync_fee_accounts_later

  class << self
    # Transfers with at least one leg among the given entries.
    def with_legs_in(entries)
      transaction_ids = entries.where(entryable_type: "Transaction").select(:entryable_id)

      where(inflow_transaction_id: transaction_ids)
        .or(where(outflow_transaction_id: transaction_ids))
        .includes(inflow_transaction: { entry: :account }, outflow_transaction: { entry: :account }, fee_transactions: :entry)
    end

    # The outflow leg's kind for a transfer into this account. Transfer::Creator,
    # Family::DataImporter, auto-matching, rules and manual matches all call
    # it (the inflow leg is always funds_movement, see kind_for_leg).
    # from_account: an investment/crypto destination only counts as a
    # contribution when the source isn't itself an investment/crypto account,
    # otherwise it's a plain funds movement.
    def kind_for_account(account, from_account: nil)
      # Money paid for or received from a person only moves between the user
      # and that person, whatever the bank side is.
      if account.clearing? || from_account&.clearing?
        "funds_movement"
      elsif account.loan?
        "loan_payment"
      elsif account.credit_card?
        "cc_payment"
      elsif account.investment? || account.crypto?
        if from_account && (from_account.investment? || from_account.crypto?)
          "funds_movement"
        else
          "investment_contribution"
        end
      elsif account.liability?
        "cc_payment"
      else
        "funds_movement"
      end
    end
  end

  def has_source_fee?
    derived_source_fee_amount > 0
  end

  def has_destination_fee?
    derived_destination_fee_amount > 0
  end

  def has_fees?
    has_source_fee? || has_destination_fee?
  end

  def total_fee
    derived_source_fee_amount + derived_destination_fee_amount
  end

  def derived_source_fee_amount
    fee_transactions.joins(:entry).where(entries: { account_id: from_account.id }).sum("entries.amount")
  end

  def derived_destination_fee_amount
    fee_transactions.joins(:entry).where(entries: { account_id: to_account.id }).sum("entries.amount")
  end

  def amount_abs
    inflow_transaction&.entry&.amount_money&.abs || Money.new(0, from_account&.currency || "USD")
  end

  def name
    acc = to_account
    if payment?
      acc ? "Payment to #{acc.name}" : "Payment"
    else
      acc ? "Transfer to #{acc.name}" : "Transfer"
    end
  end

  def payment?
    to_account&.liability?
  end

  def loan_payment?
    outflow_transaction&.kind == "loan_payment"
  end

  def liability_payment?
    outflow_transaction&.kind == "cc_payment"
  end

  def regular_transfer?
    outflow_transaction&.kind == "funds_movement"
  end

  def transfer_type
    return "loan_payment" if loan_payment?
    return "liability_payment" if liability_payment?
    "transfer"
  end

  # The kind a leg carries while this transfer exists: the outflow by the
  # destination account (unless the user chose whether it is an investment
  # contribution), the inflow always funds_movement.
  def kind_for_leg(transaction)
    return "funds_movement" if transaction.id == inflow_transaction_id
    return transaction.kind if investment_contribution_chosen?(transaction)

    Transfer.kind_for_account(to_account, from_account: from_account)
  end

  # A transfer into an investment or crypto account counts as an investment
  # contribution (a budgeted expense) by default. A user can make it a plain
  # transfer instead, e.g. when a brokerage or crypto account only converts
  # money into another currency.
  def investment_contribution_switchable?
    confirmed? && contribution_by_default?
  end

  def investment_contribution?
    kind_for_leg(outflow_transaction) == "investment_contribution"
  end
  alias_method :investment_contribution, :investment_contribution?

  # The user's explicit choice from update_investment_contribution!, or nil
  # while the transfer follows the default for its destination account.
  def investment_contribution_choice
    investment_contribution? if investment_contribution_chosen?(outflow_transaction)
  end

  # Switches the outflow between investment_contribution and funds_movement
  # and locks the kind, so provider syncs and Transfer::InvestmentKindReconciler
  # keep the choice. The Investment Contributions category follows the switch,
  # since a plain transfer is uncategorized (see
  # Transaction::UNCATEGORIZED_EXCLUDED_KINDS); any other category stays.
  #
  # @return [Boolean] false when this transfer cannot be switched
  def update_investment_contribution!(enabled)
    return false unless investment_contribution_switchable?

    Transfer.transaction do
      # Lock before reading the category, so a concurrent category change is
      # not overwritten by a value derived from a stale read.
      outflow_transaction.lock!

      outflow_attrs = { kind: enabled ? "investment_contribution" : "funds_movement" }
      category = outflow_transaction.category

      if enabled && category.nil?
        outflow_attrs[:category] = to_account.family.investment_contributions_category
      elsif !enabled && category && Category.all_investment_contributions_names.include?(category.name)
        outflow_attrs[:category] = nil
      end

      outflow_transaction.update!(outflow_attrs)
      outflow_transaction.lock_attr!(:kind)
    end

    true
  end

  # Based on the destination account rather than outflow_transaction.kind,
  # which can be stale on rows a provider sync overwrote before
  # Account::ProviderImportAdapter derived matched legs from their transfer
  # (see Transaction#payment?, which has the same to_account-based reasoning).
  def categorizable?
    return false unless to_account

    !Transaction::UNCATEGORIZED_EXCLUDED_KINDS.include?(kind_for_leg(outflow_transaction))
  end

  # Unlinking (reject/destroy) needs write access to one endpoint, plus every
  # account holding a fee transaction, since destroying the transfer deletes
  # those fees (same rule as TransfersController#unlink_permission_account).
  def unlinkable_with?(writable_account_ids)
    endpoint_account_ids.any? { |id| writable_account_ids.include?(id) } && fees_within?(writable_account_ids)
  end

  # Deleting removes both legs and every fee, so it needs write access to all
  # of those accounts.
  def deletable_with?(writable_account_ids)
    endpoint_account_ids.size == 2 &&
      endpoint_account_ids.all? { |id| writable_account_ids.include?(id) } &&
      fees_within?(writable_account_ids)
  end

  # Deletes both legs; the outflow entry's cascade destroys this transfer and
  # its fee transactions. Returns the destroyed entries.
  def destroy_with_transactions!
    leg_entries = [ outflow_transaction.entry, inflow_transaction.entry ].compact
    fee_entries = fee_transactions.filter_map(&:entry)

    Transfer.transaction { leg_entries.each(&:destroy!) }

    leg_entries + fee_entries
  end

  # Bulk edit of a transfer, with the same rules as editing it in its drawer:
  # the category goes on the outflow leg (when the transfer has one), notes on
  # the transfer, tags on both legs. Category and notes need full access to
  # both endpoints, tags only annotate access. Returns whether anything changed.
  def apply_bulk_update!(attributes, full_access:, update_tags:)
    changed = false

    Transfer.transaction do
      if full_access
        if attributes[:category_id].present? && categorizable?
          outflow_transaction.update!(category_id: attributes[:category_id])
          changed = true
        end

        if attributes[:notes].present?
          update!(notes: attributes[:notes])
          changed = true
        end
      end

      if update_tags
        tag_ids = Array.wrap(attributes[:tag_ids]).reject(&:blank?)
        [ outflow_transaction, inflow_transaction ].each do |transaction|
          transaction.tag_ids = tag_ids
          transaction.lock_attr!(:tag_ids)
        end
        changed = true
      end
    end

    changed
  end

  def reject!
    Transfer.transaction do
      RejectedTransfer.find_or_create_by!(inflow_transaction_id: inflow_transaction_id, outflow_transaction_id: outflow_transaction_id)
      destroy!
    end
  end

  # Auto-matched transfers start out pending and leave both transactions as
  # they were, so an unconfirmed suggestion never moves budgets or reports.
  # The transfer kinds (and the Investment Contributions category) only apply
  # once the user confirms the match.
  def confirm!
    Transfer.transaction do
      # Only the first confirmation records what the match replaced; confirming
      # an already confirmed transfer (e.g. one Transfer::Creator made) would
      # otherwise record the transfer's own kinds as the values to restore.
      # The status is read under the row lock the update takes anyway, so a request
      # that lost the race to a concurrent confirmation sees that confirmation
      # instead of its own stale copy. A transfer rejected meanwhile raises
      # RecordNotFound rather than leaving match data on legs with no transfer.
      record_origin = Transfer.lock.find(id).status != "confirmed"
      # Raises RecordNotFound when the transfer was removed in the meantime,
      # for example with an unsplit part, instead of giving its surviving leg a
      # transfer kind.
      Transfer.lock.find(id)
      update!(status: "confirmed")

      # The kind is determined by the DESTINATION account (inflow), matching Transfer::Creator logic
      outflow_kind = Transfer.kind_for_account(to_account, from_account: from_account)
      outflow_attrs = { kind: outflow_kind }

      if outflow_kind == "investment_contribution" && outflow_transaction.category_id.blank?
        category = to_account.family.investment_contributions_category
        outflow_attrs[:category_id] = category.id if category.present?
      end

      inflow_attrs = { kind: "funds_movement" }
      category_cleared = []

      # A plain transfer or card payment is uncategorized (see
      # Transaction::UNCATEGORIZED_EXCLUDED_KINDS), so a category either leg
      # carried as a standalone transaction no longer applies. The lock keeps
      # a provider sync or rule from putting it back.
      unless categorizable?
        [ [ inflow_transaction, inflow_attrs ], [ outflow_transaction, outflow_attrs ] ].each do |transaction, attrs|
          next if transaction.category_id.blank?

          attrs[:category_id] = nil
          category_cleared << transaction
        end
      end

      apply_match_attributes!(inflow_transaction, inflow_attrs, record_origin:)
      apply_match_attributes!(outflow_transaction, outflow_attrs, record_origin:)
      category_cleared.each { |transaction| transaction.lock_attr!(:category_id) }
    end

    # The legs just stopped being ordinary transactions, so a bill suggestion
    # detected from them can now be retired. A family that never syncs would
    # otherwise keep it until someone reruns detection by hand. Scheduling
    # waits for every enclosing transaction: the debounce timestamp lives in
    # the cache, and a rolled-back confirmation must not supersede a queued run.
    family = to_account.family
    ActiveRecord.after_all_transactions_commit { RecurringTransaction.identify_patterns_for(family) }
  end

  def date
    inflow_transaction&.entry&.date
  end

  def sync_account_later
    inflow_transaction&.entry&.sync_account_later
    outflow_transaction&.entry&.sync_account_later
    fee_transactions.each { |t| t.entry&.sync_account_later }
  end

  def to_account
    inflow_transaction&.entry&.account
  end

  def from_account
    outflow_transaction&.entry&.account
  end

  private
    def endpoint_account_ids
      [ from_account&.id, to_account&.id ].compact
    end

    def fees_within?(account_ids)
      fee_transactions.all? { |fee| fee.entry.nil? || account_ids.include?(fee.entry.account_id) }
    end

    # Reads the status under the lock. When a confirm committed after the
    # caller loaded this transfer, the legs it loaded are stale too, so they are
    # read again: release_transactions resets the kinds the confirm set.
    def lock_row
      current_status = Transfer.where(id: id).lock.pick(:status)
      return if current_status.nil? || current_status == status

      self.status = current_status
      inflow_transaction&.reload
      outflow_transaction&.reload
    end

    def contribution_by_default?
      to_account.present? && Transfer.kind_for_account(to_account, from_account: from_account) == "investment_contribution"
    end

    # The outflow kind update_investment_contribution! set and locked.
    def investment_contribution_chosen?(transaction)
      transaction.locked?(:kind) &&
        %w[investment_contribution funds_movement].include?(transaction.kind) &&
        contribution_by_default?
    end

    # Sets the values a confirmed match gives a leg. On the first confirmation
    # it records each one, with the value it replaced, as a transfer_match
    # enrichment, so that revert_match_attributes! can undo only what the match
    # set. The record is written even when the value doesn't change, so a kind
    # that predates the match is kept.
    def apply_match_attributes!(transaction, attrs, record_origin:)
      previous = attrs.to_h { |attr, _value| [ attr.to_s, transaction.public_send(attr) ] }

      transaction.update!(attrs)
      return unless record_origin

      attrs.each do |attr, value|
        enrichment = transaction.data_enrichments.find_or_initialize_by(attribute_name: attr.to_s, source: MATCH_ENRICHMENT_SOURCE)
        enrichment.update!(value: value, metadata: { "previous" => previous[attr.to_s] })
      end
    end

    # Puts back the kind and category a confirmed match set, as long as the
    # transaction still has the value the match gave it; a value changed since
    # then belongs to the user and stays. Transfers confirmed without a record
    # (made by Transfer::Creator, imported, or confirmed before the origin was
    # recorded) and kinds the user changed (update_investment_contribution!)
    # fall back to the standard kind.
    def revert_match_attributes!(transaction)
      recorded = transaction.data_enrichments.where(source: MATCH_ENRICHMENT_SOURCE).index_by(&:attribute_name)
      attrs = {}

      if transaction.transfer?
        previous_kind = recorded["kind"].metadata["previous"] if set_by_match?(transaction, recorded["kind"])
        attrs[:kind] = previous_kind.presence || "standard"
        # A kind locked by update_investment_contribution! belonged to this transfer.
        attrs[:locked_attributes] = transaction.locked_attributes.except("kind") if transaction.locked?(:kind)
      end

      if set_by_match?(transaction, recorded["category_id"])
        attrs[:category_id] = recorded["category_id"].metadata["previous"]
      end

      # confirm! cleared and locked the category of a plain transfer; let rules
      # and syncs categorize the standalone transaction again.
      if attrs.key?(:category_id) || (transaction.category_id.nil? && transaction.locked?(:category_id))
        attrs[:locked_attributes] = attrs.fetch(:locked_attributes, transaction.locked_attributes).except("category_id")
      end

      transaction.update!(attrs) if attrs.any?
      DataEnrichment.where(id: recorded.values.map(&:id)).delete_all if recorded.any?
    end

    def set_by_match?(transaction, enrichment)
      enrichment.present? && enrichment.metadata.is_a?(Hash) && enrichment.metadata.key?("previous") &&
        enrichment.value == transaction.public_send(enrichment.attribute_name)
    end

    def remember_clearing_legs
      deleted_leg_key = destroyed_by_association&.foreign_key&.to_s
      @clearing_leg_entry_ids = { "inflow_transaction_id" => inflow_transaction, "outflow_transaction_id" => outflow_transaction }
        .reject { |key, _| key == deleted_leg_key }
        .values
        .filter_map(&:entry)
        .select { |entry| entry.account&.clearing? }
        .map(&:id)
    end

    # Loads the legs afresh: the in-memory ones still point at this transfer.
    def destroy_clearing_legs
      @cleared_accounts = Entry.where(id: @clearing_leg_entry_ids).find_each.map do |entry|
        entry.destroy!
        [ entry.account_id, entry.date ]
      end
    end

    # After commit, so a clearing account deleted in the same transaction is
    # simply skipped.
    def sync_clearing_accounts
      Array(@cleared_accounts).group_by(&:first).each do |account_id, rows|
        Account.find_by(id: account_id)&.sync_later(window_start_date: rows.map(&:last).min)
      end
    end

    # Gives each surviving transaction back its standalone state. When the
    # transfer goes because one leg is being deleted (dependent: :destroy on
    # Transaction), that leg is skipped.
    def release_transactions
      deleted_leg_key = destroyed_by_association&.foreign_key&.to_s
      # Read under lock: a stale copy that missed a concurrent confirmation
      # would otherwise leave the match's kinds and categories on the legs.
      confirmed_now = Transfer.lock.where(id: id).pick(:status) == "confirmed"

      { "inflow_transaction_id" => inflow_transaction, "outflow_transaction_id" => outflow_transaction }.each do |key, transaction|
        next if transaction.nil? || key == deleted_leg_key
        next unless Transaction.exists?(transaction.id)
        begin
          # A pending auto-match never changed the kind (see #confirm!), so a
          # transfer kind on its transactions predates the match and stays.
          revert_match_attributes!(transaction) if confirmed_now
          # The entry survives this destroy (only the Transfer join row and
          # fee transactions go away), but its idempotency_key must not: a
          # later retry of the original create request looks up that key,
          # finds no Transfer anymore, and would otherwise hit the unique
          # index on the stale entry and raise instead of creating a new
          # transfer (see Transfer::Creator#find_existing_transfer).
          transaction.entry.update!(idempotency_key: nil) if transaction.entry&.idempotency_key.present?
        rescue ActiveRecord::RecordNotFound
        rescue NoMethodError
          next
        end
      end
    end

    # Runs under lock_row's row lock, which also holds off a fee being
    # attached meanwhile (its foreign key check waits for the lock).
    def remember_fee_entries
      @fee_entries = fee_transactions.includes(:entry).filter_map(&:entry)
    end

    # Skips an account deleted in the same transaction (account or family
    # deletion), which has no balance left to correct. The destroy has already
    # committed, so a failed enqueue is reported and left to the next sync.
    def sync_fee_accounts_later
      start_dates = Array(@fee_entries).group_by(&:account_id).transform_values { |entries| entries.map(&:date).min }
      Account.where(id: start_dates.keys).find_each do |account|
        account.sync_later(window_start_date: start_dates[account.id])
      rescue StandardError => e
        Rails.error.report(e, handled: true, context: { transfer_id: id, account_id: account.id })
      end
    end

    def transfer_has_different_accounts
      return unless inflow_transaction&.entry && outflow_transaction&.entry
      errors.add(:base, :different_accounts) if to_account == from_account
    end

    def transfer_has_same_family
      return unless inflow_transaction&.entry && outflow_transaction&.entry
      errors.add(:base, :same_family) unless to_account&.family == from_account&.family
    end

    def transfer_has_opposite_amounts
      return unless inflow_transaction&.entry && outflow_transaction&.entry

      inflow_entry = inflow_transaction.entry
      outflow_entry = outflow_transaction.entry

      inflow_amount_raw = inflow_entry.amount
      outflow_amount_raw = outflow_entry.amount

      errors.add(:base, :opposite_amounts) unless inflow_amount_raw.negative? && outflow_amount_raw.positive?

      if inflow_entry.currency == outflow_entry.currency
        errors.add(:base, :opposite_amounts) if inflow_amount_raw + outflow_amount_raw != 0
      end
    end

    def transfer_within_date_range
      return unless inflow_transaction&.entry && outflow_transaction&.entry

      date_diff = (inflow_transaction.entry.date - outflow_transaction.entry.date).abs
      max_days = status == "confirmed" ? 30 : 4
      errors.add(:base, :within_days, count: max_days) if date_diff > max_days
    end
end
