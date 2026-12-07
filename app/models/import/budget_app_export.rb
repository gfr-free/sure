# Imports of budgeting-app exports (Actual, YNAB, Mint): the column mappings
# are preset when the import is created, and each row becomes a categorized
# transaction in its mapped account.
module Import::BudgetAppExport
  extend ActiveSupport::Concern

  included do
    after_create :set_mappings
  end

  def import!
    transaction do
      mappings.each(&:create_mappable!)

      rows.each do |row|
        account = mappings.accounts.mappable_for(row.account)
        category = mappings.categories.mappable_for(row.category)

        entry = account.entries.build \
          date: row.date_iso,
          amount: row.signed_amount,
          name: row.name,
          currency: account.currency.presence || family.currency,
          notes: row.notes,
          entryable: Transaction.new(category: category),
          import: self

        entry.save!
      end
    end
  end

  private
    def set_mappings
      assign_attributes(self.class.default_column_mappings)
      save!
    end
end
