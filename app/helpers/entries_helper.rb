module EntriesHelper
  SplitGroup = Data.define(:parent, :children)

  def group_split_entries(entries, split_parents)
    return entries if split_parents.blank?

    result = []
    seen_parent_ids = Set.new

    entries.each do |entry|
      if entry.split_child? && split_parents[entry.parent_entry_id]
        parent_id = entry.parent_entry_id
        next if seen_parent_ids.include?(parent_id)

        seen_parent_ids.add(parent_id)
        # Same order as Entry.in_split_order, which the split detail and edit views use.
        children = entries.select { |e| e.parent_entry_id == parent_id }
                          .sort_by { |e| [ e.created_at, e.id ] }
        result << SplitGroup.new(parent: split_parents[parent_id], children: children)
      else
        result << entry
      end
    end

    result
  end

  def entries_by_date(entries, totals: false)
    transfer_groups = entries.group_by do |entry|
      # Only check for transfer if it's a transaction
      next nil unless entry.entryable_type == "Transaction"
      entry.entryable.transfer&.id
    end

    # For a more intuitive UX, we do not want to show the same transfer twice in the list
    deduped_entries = transfer_groups.flat_map do |transfer_id, grouped_entries|
      if transfer_id.nil? || grouped_entries.size == 1
        grouped_entries
      else
        # Show the outflow leg, unless only the inflow sits on an active account
        # (the list can include disabled accounts), so the shown leg stays editable.
        [ grouped_entries.min_by { |e| [ e.account.disabled? ? 1 : 0, e.entryable.transfer_as_inflow.present? ? 1 : 0 ] } ]
      end
    end

    rates = family_currency_rates(deduped_entries) if totals

    deduped_entries.group_by(&:date).sort.reverse_each.map do |date, grouped_entries|
      content = capture do
        yield grouped_entries
      end

      next if content.blank?

      render partial: "entries/entry_group", locals: { date:, entries: grouped_entries, content:, totals:, rates: }
    end.compact.join.html_safe
  end

  # Rates for the extra family-currency day total, loaded once for the whole
  # list. Nil when every entry is already in the family currency.
  def family_currency_rates(entries)
    family_currency = Current.family&.primary_currency_code
    return if family_currency.blank? || entries.all? { |entry| entry.currency == family_currency }

    ExchangeRate::Lookup.new(currencies: entries.map(&:currency), dates: entries.map(&:date), to: family_currency)
  end

  def show_family_currency_total?(entries, rates)
    rates.present? && entries.any? { |entry| entry.currency != rates.to }
  end

  def entry_name_detailed(entry)
    [
      entry.date,
      format_money(entry.amount_money),
      entry.account.name,
      entry.name
    ].join(" • ")
  end
end
