# Nothing has read or written imports.normalized_csv_str since the import
# flow moved to raw_file_str, but installs from that time still hold a
# plaintext copy of their uploaded CSVs in it. Rolling back restores the
# empty column, not the old copies.
class RemoveNormalizedCsvStrFromImports < ActiveRecord::Migration[8.1]
  def change
    remove_column :imports, :normalized_csv_str, :string
  end
end
