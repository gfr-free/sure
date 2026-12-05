class Transactions::BulkDeletionsController < ApplicationController
  def create
    # Exclude split children from bulk delete - they must be deleted via unsplit on parent
    # Only allow deletion from accounts where user has owner or full_control permission
    writable_account_ids = writable_accounts.pluck(:id)
    entry_ids = bulk_delete_params[:entry_ids]

    # A selected transfer leg deletes the whole transfer (both legs and fees),
    # which needs write access to every account involved; otherwise it is kept.
    transfers = Transfer.with_legs_in(Current.accessible_entries.where(id: entry_ids)).to_a
    # A leg that is a split part can't be deleted on its own (it would leave
    # the split short), so its transfer stays until the user removes it.
    kept_on_split_part, others = transfers.partition(&:split_part_leg?)
    deletable, kept = others.partition { |transfer| transfer.deletable_with?(writable_account_ids.to_set) }
    # Legs (and the fees of deleted transfers) never go through the per-entry
    # delete, so nothing is destroyed or counted twice.
    transfer_entry_ids = transfers.flat_map { |transfer| [ transfer.inflow_transaction.entry&.id, transfer.outflow_transaction.entry&.id ] } +
      deletable.flat_map { |transfer| transfer.fee_transactions.map { |fee| fee.entry&.id } }
    transfer_entry_ids.compact!

    entries_scope = Current.family.entries
                      .where(account_id: writable_account_ids)
                      .where(parent_entry_id: nil)
                      .where.not(id: transfer_entry_ids)

    kept_split_parents = []
    destroyed = Entry.transaction do
      per_entry = entries_scope.where(id: entry_ids).filter_map do |entry|
        entry.destroy_unless_split_part_transferred!
      rescue Entry::SplitPartTransferredError
        kept_split_parents << entry
        nil
      end

      per_entry + deletable.flat_map(&:destroy_with_transactions!)
    end
    destroyed.map(&:account).uniq.each(&:sync_later)

    alerts = []
    alerts << t(".transfers_kept", count: kept.size) if kept.any?
    alerts << t(".split_part_transfers_kept", count: kept_on_split_part.size) if kept_on_split_part.any?
    alerts << t(".part_transferred", count: kept_split_parents.size) if kept_split_parents.any?
    flash_options = { notice: "#{destroyed.count} transaction#{destroyed.count == 1 ? "" : "s"} deleted" }
    flash_options[:alert] = alerts.join(" ") if alerts.any?

    redirect_back_or_to transactions_url, **flash_options
  end

  private
    def bulk_delete_params
      params.require(:bulk_delete).permit(entry_ids: [])
    end

    def writable_accounts
      Current.family.accounts.writable_by(Current.user)
    end
end
