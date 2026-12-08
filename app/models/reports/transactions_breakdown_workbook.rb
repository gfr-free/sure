# The Activity Breakdown as an Excel workbook: one row per category, one
# column per month, income and expenses in separate blocks. Amounts are
# numbers in the family currency (formatted with its ISO 4217 code), and every
# row and block total is a SUM formula, so the sheet stays correct when a
# figure is edited. Category names are user input and always stored as text,
# never as a formula (CWE-1236).
class Reports::TransactionsBreakdownWorkbook
  # `breakdown` is ReportsController#build_monthly_breakdown_for_export:
  # { months: [Date], income: [row], expenses: [row] }, where each row is
  # { category:, uncategorized:, months: { Date => amount }, total: }.
  def initialize(breakdown:, currency:, start_date:, end_date:)
    @breakdown = breakdown
    @currency = Money::Currency.new(currency)
    @start_date = start_date
    @end_date = end_date
  end

  def to_xlsx
    package = Axlsx::Package.new
    package.use_shared_strings = true
    workbook = package.workbook
    @styles = build_styles(workbook)

    workbook.add_worksheet(name: label("sheet_name")) do |sheet|
      sheet.add_row [ label("title") ], types: [ :string ], style: @styles[:title]
      sheet.add_row [ label("period", start_date: I18n.l(@start_date, format: :long), end_date: I18n.l(@end_date, format: :long)) ], types: [ :string ]
      sheet.add_row []

      header = [ label("category") ] + months.map { |month| I18n.l(month, format: "%b %Y") } + [ label("total") ]
      sheet.add_row header, types: Array.new(header.size, :string), style: @styles[:header]
      header_row = sheet.rows.size

      add_section(sheet, label("income"), label("total_income"), @breakdown[:income])
      add_section(sheet, label("expenses"), label("total_expenses"), @breakdown[:expenses])

      sheet.sheet_view.pane do |pane|
        pane.state = :frozen
        pane.x_split = 1
        pane.y_split = header_row
        pane.top_left_cell = "B#{header_row + 1}"
      end
      sheet.column_widths(*([ 28 ] + Array.new(months.size + 1, 14)))
    end

    package.to_stream.read
  end

  private
    def months
      @breakdown[:months]
    end

    def add_section(sheet, label, total_label, rows)
      return if rows.empty?

      sheet.add_row [ label ], types: [ :string ], style: @styles[:section]
      first = sheet.rows.size + 1

      rows.each do |row|
        number = sheet.rows.size + 1
        name = row[:uncategorized] ? I18n.t("reports.transactions_breakdown.table.uncategorized") : row[:category]
        amounts = months.map { |month| rounded(row[:months][month] || 0) }
        values = [ name ] + amounts + [ "=SUM(#{column(1)}#{number}:#{column(months.size)}#{number})" ]
        sheet.add_row values,
          types: [ :string ] + Array.new(months.size, :float) + [ nil ],
          style: [ nil ] + Array.new(months.size + 1, @styles[:amount]),
          escape_formulas: [ true ] + Array.new(months.size + 1, false)
      end

      last = sheet.rows.size
      totals = (1..months.size + 1).map { |index| "=SUM(#{column(index)}#{first}:#{column(index)}#{last})" }
      sheet.add_row [ total_label ] + totals,
        types: [ :string ] + Array.new(totals.size, nil),
        style: [ @styles[:total_label] ] + Array.new(totals.size, @styles[:total_amount]),
        escape_formulas: [ true ] + Array.new(totals.size, false)
      sheet.add_row []
    end

    def rounded(amount)
      BigDecimal(amount.to_s).round(@currency.default_precision).to_f
    end

    def column(index)
      Axlsx.col_ref(index)
    end

    # The ISO 4217 code rather than a symbol: "$" alone is ambiguous, and Excel
    # applies the reader's own digit grouping and decimal mark to the number.
    def build_styles(workbook)
      decimals = @currency.default_precision.positive? ? ".#{'0' * @currency.default_precision}" : ""
      # [$CODE] is Excel's currency-symbol token. caxlsx writes format codes
      # into the XML attribute unescaped, so a quoted literal would corrupt it.
      code = "[$#{@currency.iso_code}]"
      amount_format = "#,##0#{decimals} #{code};-#,##0#{decimals} #{code}"
      styles = workbook.styles
      {
        title: styles.add_style(b: true, sz: 14),
        header: styles.add_style(b: true, border: { style: :thin, color: "000000", edges: [ :bottom ] }),
        section: styles.add_style(b: true),
        amount: styles.add_style(format_code: amount_format),
        total_label: styles.add_style(b: true),
        total_amount: styles.add_style(b: true, format_code: amount_format, border: { style: :thin, color: "000000", edges: [ :top ] })
      }
    end

    # Not named `t`: i18n-tasks would read `t("period")` as the top-level key
    # `period` and then report the real `period.*` keys as unused.
    def label(key, **options)
      I18n.t("reports.transactions_breakdown.workbook.#{key}", **options)
    end
end
