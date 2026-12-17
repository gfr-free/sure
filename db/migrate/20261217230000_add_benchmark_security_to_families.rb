class AddBenchmarkSecurityToFamilies < ActiveRecord::Migration[8.1]
  def change
    add_reference :families, :benchmark_security,
      type: :uuid,
      null: true,
      foreign_key: { to_table: :securities, on_delete: :nullify }
  end
end
