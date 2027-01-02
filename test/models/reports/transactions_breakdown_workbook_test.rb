require "test_helper"
require "zip"

class Reports::TransactionsBreakdownWorkbookTest < ActiveSupport::TestCase
  JANUARY = Date.new(2026, 1, 1)
  FEBRUARY = Date.new(2026, 2, 1)

  setup do
    @breakdown = {
      months: [ JANUARY, FEBRUARY ],
      income: [
        { category: "Salary", uncategorized: false, months: { JANUARY => BigDecimal("3000"), FEBRUARY => BigDecimal("3100.5") }, total: BigDecimal("6100.5") }
      ],
      expenses: [
        { category: "=HYPERLINK(\"http://evil.test\",\"x\")", uncategorized: false, months: { JANUARY => BigDecimal("12.345") }, total: BigDecimal("12.345") },
        { category: "Uncategorized", uncategorized: true, months: { FEBRUARY => BigDecimal("40") }, total: BigDecimal("40") }
      ]
    }
  end

  test "every part of the package is well-formed XML" do
    Zip::File.open_buffer(StringIO.new(build)).each do |part|
      next unless part.name.end_with?(".xml", ".rels")

      document = Nokogiri::XML(part.get_input_stream.read) { |config| config.strict }
      assert document.root, "#{part.name} has a root element"
    end
  end

  test "amounts are numbers and totals are SUM formulas" do
    sheet = sheet_xml(build)

    salary = row_cells(sheet, "Salary")
    assert_equal [ "3000.0", "3100.5" ], salary[1, 2].map { |cell| cell.at_xpath("x:v", ns).text }
    assert_equal "SUM(B6:C6)", salary[3].at_xpath("x:f", ns).text

    income_total = row_cells(sheet, I18n.t("reports.transactions_breakdown.workbook.total_income"))
    assert_equal [ "SUM(B6:B6)", "SUM(C6:C6)", "SUM(D6:D6)" ], income_total[1..].map { |cell| cell.at_xpath("x:f", ns).text }
  end

  test "amounts are rounded to the currency's minor unit" do
    sheet = sheet_xml(build)

    cells = sheet.xpath("//x:row", ns).flat_map { |row| row.xpath("x:c[x:v]", ns).to_a }
    assert cells.any? { |cell| cell.at_xpath("x:v", ns).text == "12.35" }, "12.345 EUR is stored as 12.35"
  end

  test "a category name that looks like a formula stays text" do
    xlsx = build
    sheet = sheet_xml(xlsx)

    assert_empty sheet.xpath("//x:f[contains(., 'HYPERLINK')]", ns), "the category name is not written as a formula"
    assert_includes shared_strings(xlsx), "=HYPERLINK(\"http://evil.test\",\"x\")"
  end

  test "the amount format names the ISO 4217 currency code" do
    styles = Nokogiri::XML(entry(build, "xl/styles.xml"))

    assert styles.xpath("//x:numFmt", ns).any? { |format| format["formatCode"] == "#,##0.00 [$EUR];-#,##0.00 [$EUR]" }
  end

  test "labels follow the locale and the uncategorized row is translated" do
    I18n.with_locale(:de) do
      strings = shared_strings(build)

      assert_includes strings, "Einnahmen gesamt"
      assert_includes strings, I18n.t("reports.transactions_breakdown.table.uncategorized", locale: :de)
      assert_includes strings, I18n.l(JANUARY, format: "%b %Y", locale: :de)
    end
  end

  private
    def build
      Reports::TransactionsBreakdownWorkbook.new(
        breakdown: @breakdown, currency: "EUR", start_date: JANUARY, end_date: FEBRUARY.end_of_month
      ).to_xlsx
    end

    def ns
      { "x" => "http://schemas.openxmlformats.org/spreadsheetml/2006/main" }
    end

    def entry(xlsx, name)
      Zip::File.open_buffer(StringIO.new(xlsx)).read(name)
    end

    def sheet_xml(xlsx)
      Nokogiri::XML(entry(xlsx, "xl/worksheets/sheet1.xml"))
    end

    def shared_strings(xlsx)
      Nokogiri::XML(entry(xlsx, "xl/sharedStrings.xml")).xpath("//x:si", ns).map(&:text)
    end

    # The cells of the row whose first cell is the shared string `label`.
    def row_cells(sheet, label, xlsx: build)
      index = shared_strings(xlsx).index(label)
      row = sheet.xpath("//x:row", ns).find do |candidate|
        first = candidate.at_xpath("x:c", ns)
        first && first["t"] == "s" && first.at_xpath("x:v", ns).text == index.to_s
      end
      assert row, "row #{label} exists"
      row.xpath("x:c", ns).to_a
    end
end
