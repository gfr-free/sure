module ReportsHelper
  # Report links keep the report filters, the trend selection and the
  # granularity. Without this, changing period or sort would drop them.
  def report_view_path(**overrides)
    base = trend_link_params.merge(
      period_type: @period_type,
      start_date: @start_date,
      end_date: @end_date,
      sort_by: params[:sort_by],
      sort_direction: params[:sort_direction]
    )

    reports_path(base.merge(overrides).compact)
  end

  # Picker links only carry the period start; end_date would pin the end and
  # fight the picker's own period.
  def report_picker_view_path(**overrides)
    base = trend_link_params.merge(period_type: @period_type, start_date: @start_date)

    picker_reports_path(base.merge(overrides).compact)
  end

  # Preserve a granularity the user chose, even when it matches the range's
  # automatic default. Without the explicit check, Year on a long range would
  # be dropped and a later short-range link would fall back to Month.
  def trend_granularity_param
    @trend_granularity if %w[month year].include?(params[:trend_granularity])
  end

  def trend_link_params
    base = { trend_category_ids: @category_selection&.selected_values.presence, **reports_filter_params }
    base[:trend_granularity] = trend_granularity_param if trend_granularity_param.present?
    base
  end

  # Where a breakdown row links: its category's transactions in the period.
  # /transactions only lists Transaction rows, so trade-only rows (e.g. Other
  # Investments) link nowhere rather than to an empty list.
  # The filter menu tabs Reports offers: the ones that select what a report
  # counts. Dates come from the period tabs; status, AI, attachment and
  # reconciliation filters are about single transactions.
  REPORTS_FILTERS = %w[account_filter category_filter merchant_filter tag_filter].freeze

  def reports_excluded_filters
    transaction_search_filters.map { |filter| filter[:key] } - REPORTS_FILTERS
  end

  # The report's parameters besides the filter, for the filter menu's form.
  def report_view_fields
    {
      period_type: @period_type, start_date: params[:start_date], end_date: params[:end_date],
      sort_by: params[:sort_by], sort_direction: params[:sort_direction], trend_granularity: trend_granularity_param
    }.compact_blank
  end

  # The saved filter's date range a report period suggests: the running
  # month or year where the report shows the current one, else its dates.
  def saved_filter_date_range_for_report(period_type, start_date)
    case period_type
    when :monthly then start_date == Date.current.beginning_of_month ? "current_month" : "fixed"
    when :ytd then start_date == Date.current.beginning_of_year ? "current_year" : "fixed"
    when :all_time then "none"
    else "fixed"
    end
  end

  # The report filter's accounts, merchants and tags go along; the row's
  # category replaces a category filter, since the row lies inside it.
  def breakdown_transactions_path(item, start_date, end_date, filter: nil)
    return unless item[:has_transactions] && start_date.present? && end_date.present?

    query = (filter&.to_params || {}).except("categories")
    query = query.merge("categories" => [ item[:category_filter_value] ], "start_date" => start_date, "end_date" => end_date)
    transactions_path(q: query)
  end

  # The Reports filters that period controls carry over, so changing the dates
  # keeps the filter that is applied.
  def reports_filter_params
    { q: report_filter.to_params.presence }.compact
  end

  # The same filters as form fields named as the filter menu names them, for
  # forms that send the report's other parameters.
  def reports_filter_fields
    report_filter.to_params.transform_keys { |key| "q[#{key}]" }
  end

  # Where a badge's x goes. Only the report's own parameters are passed on,
  # never the raw query string, so a crafted key can't become a URL option.
  def report_clear_filter_path(param_key, param_value)
    clear_filter_reports_path(
      param_key: param_key, param_value: param_value, **report_view_fields,
      trend_category_ids: @category_selection&.selected_values.presence, **reports_filter_params
    )
  end

  # The active filters as badges: [key, value] pairs, one per value.
  def reports_filter_badges
    report_filter.to_params.flat_map { |key, values| values.map { |value| [ key, value ] } }
  end

  # Returns the DS::Pill tone for a given tax treatment. Mirrors the
  # mapping used by `accounts/_tax_treatment_badge.html.erb` so the
  # report and the per-account badge stay visually aligned.
  def tax_treatment_pill_tone(treatment)
    case treatment.to_sym
    when :tax_exempt     then :green
    when :tax_deferred   then :indigo  # was raw blue-500/10 → closest DS tone
    when :tax_advantaged then :violet  # was raw purple-500/10 → closest DS tone
    else                      :neutral
    end
  end

  # Generate SVG polyline points for a sparkline chart
  # Returns empty string if fewer than 2 data points (can't draw a line with 1 point)
  def sparkline_points(values, width: 60, height: 16)
    return "" if values.nil? || values.length < 2 || values.all? { |v| v.nil? || v.zero? }

    nums = values.map(&:to_f)
    max_val = nums.max
    min_val = nums.min
    range = max_val - min_val
    range = 1.0 if range.zero?

    points = nums.each_with_index.map do |val, i|
      x = (i.to_f / [ nums.length - 1, 1 ].max) * width
      y = height - ((val - min_val) / range * (height - 2)) - 1
      "#{x.round(1)},#{y.round(1)}"
    end

    points.join(" ")
  end

  # Calculate cumulative net values from trends data
  def cumulative_net_values(trends)
    return [] if trends.nil?

    running = 0
    trends.map { |t| running += t[:net].to_i; running }
  end

  # Check if trends data has enough points for sparklines (need at least 2)
  def has_sparkline_data?(trends_data)
    trends_data&.length.to_i >= 2
  end

  # Treemap nodes for the "Spending vs normal" section: each drawable row of
  # the comparison (IncomeStatement::SpendingComparison#row_json) plus the
  # formatted labels, the tooltip lines and the Transactions link.
  def spending_treemap_nodes(comparison, start_date:, end_date:)
    comparison.drawable_rows.map do |row|
      labelled = row.subcategories.size > 1
      spending_treemap_node(comparison, row, start_date:, end_date:).merge(
        children: row.subcategories.map do |sub|
          spending_treemap_node(comparison, sub, parent: row, direct_label: labelled, start_date:, end_date:)
        end
      )
    end
  end

  # The change list: rows that moved against normal, with the bar width as a
  # share of the largest change.
  def spending_changes(comparison, start_date:, end_date:)
    changes = comparison.changes
    max_change = changes.map { |row| row.change.abs }.max

    changes.map do |row|
      {
        row: row,
        width: (row.change.abs / max_change * 100).round(1),
        amount_label: "#{row.change.negative? ? "−" : "+"}#{spending_money(row.change.abs, precision: 0)}",
        href: spending_category_href(row.category, start_date:, end_date:)
      }
    end
  end

  private
    def spending_treemap_node(comparison, row, start_date:, end_date:, parent: nil, direct_label: false)
      name = row.direct && direct_label ? t("reports.spending_vs_normal.direct", category: row.category.name) : row.category.name

      comparison.row_json(row).merge(
        name: name,
        direct: row.direct,
        total: row.total.to_f,
        total_label: spending_money(row.total, precision: 0),
        ratio: row.ratio&.to_f,
        change_sign: row.change && (row.change.negative? ? -1 : 1),
        has_normal: comparison.comparable? && !row.normal.nil?,
        description: spending_description(comparison, row, parent && name != parent.category.name ? t("reports.spending_vs_normal.tooltip.path", parent: parent.category.name, category: name) : name),
        href: spending_category_href(row.category, start_date:, end_date:)
      )
    end

    def spending_description(comparison, row, name)
      lines = [ t("reports.spending_vs_normal.tooltip.total", category: name, amount: spending_money(row.total)) ]
      unless comparison.comparable? && row.normal
        return lines << t("reports.spending_vs_normal.tooltip.no_normal")
      end

      lines << t("reports.spending_vs_normal.tooltip.normal", amount: spending_money(row.normal))
      if row.change.abs >= IncomeStatement::SpendingComparison::MIN_CHANGE
        direction = row.change.negative? ? "less" : "more"
        amount = spending_money(row.change.abs)
        lines << if row.ratio
          t("reports.spending_vs_normal.tooltip.#{direction}", amount: amount, percent: number_to_percentage(row.ratio.abs * 100, precision: 0))
        else
          t("reports.spending_vs_normal.tooltip.#{direction}_no_percent", amount: amount)
        end
      end
      lines
    end

    def spending_money(amount, precision: 2)
      Money.new(amount, Current.family.currency).format(precision: precision)
    end

    def spending_category_href(category, start_date:, end_date:)
      transactions_path(q: { categories: [ category.filter_value ], start_date: start_date, end_date: end_date })
    end
end
