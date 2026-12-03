class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # A cache version for the rows of the current scope ("count-max"): the
  # count catches a removed row, the full-precision timestamp an update. One
  # query, run on every call; Relation#cache_version memoizes per relation,
  # so an association reused across a change would keep its old version.
  def self.data_version(column = :updated_at)
    count, max_at = pick(Arel.sql("count(*)"), arel_table[column].maximum)
    "#{count.to_i}-#{max_at&.to_f}"
  end
end
