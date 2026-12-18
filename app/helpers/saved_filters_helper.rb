module SavedFiltersHelper
  def current_user_saved_filters
    @current_user_saved_filters ||= Current.user ? Current.user.saved_filters.alphabetically.to_a : []
  end

  def saved_filter_date_range_options(filters)
    ranges = SavedFilter::DATE_RANGES
    ranges -= %w[fixed] unless filters.key?("start_date") || filters.key?("end_date")
    ranges.map { |range| [ t("saved_filters.date_ranges.#{range}"), range ] }
  end
end
