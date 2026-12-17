require "test_helper"

class StyledFormBuilderTest < ActionView::TestCase
  include ApplicationHelper

  setup do
    @builder = StyledFormBuilder.new(:account_statement, nil, self, {})
  end

  test "a labelled file field sits in a form field with its label" do
    field = Nokogiri::HTML.fragment(@builder.file_field(:files, label: "Statement files")).at(".form-field")

    assert field, "expected the file input wrapped in a .form-field"
    assert_equal "account_statement_files", field.at("label.form-field__label")["for"]
    assert_includes field.at("input[type=file]")["class"].split, "file:bg-container-inset"
  end

  # text-destructive inverts in dark mode; a raw palette class does not.
  test "a required field marks its label with the destructive token" do
    field = Nokogiri::HTML.fragment(@builder.text_field(:name, label: "Name", required: true))
    marker = field.at("label.form-field__label span")

    assert marker, "expected a required marker in the label"
    assert_equal "*", marker.text
    assert_includes marker["class"].split, "text-destructive"
  end

  # The dropzones pass `hidden` and draw their own target: no wrapper, and
  # their classes merged in rather than replaced.
  test "an unlabelled file field comes back bare and keeps the caller's classes" do
    fragment = Nokogiri::HTML.fragment(@builder.file_field(:files, class: "hidden"))

    assert_nil fragment.at(".form-field")
    assert_includes fragment.at("input[type=file]")["class"].split, "hidden"
  end

  test "an entry date field starts the day after the earliest date the model accepts" do
    entry = Entry.new(date: Date.new(2026, 3, 4))
    builder = StyledFormBuilder.new(:entry, entry, self, {})
    input = Nokogiri::HTML.fragment(builder.entry_date_field(:date, label: "Date")).at("input[type=date]")

    assert_equal (Entry.min_supported_date + 1.day).iso8601, input["min"]
    assert_equal "2026-03-04", input["value"]
    assert_nil input["max"]
    assert_not Entry.new(date: Entry.min_supported_date).tap(&:validate).errors[:date].empty?
    assert_empty Entry.new(date: Entry.min_supported_date + 1.day).tap(&:validate).errors[:date]
  end

  test "an entry date field defaults to today and can be capped at today" do
    travel_to Time.zone.local(2026, 5, 6, 12) do
      builder = StyledFormBuilder.new(:entry, Entry.new, self, {})
      input = Nokogiri::HTML.fragment(builder.entry_date_field(:date, past_only: true)).at("input[type=date]")

      assert_equal "2026-05-06", input["value"]
      assert_equal "2026-05-06", input["max"]
    end
  end

  test "a saved entry with its date cleared stays blank instead of showing today" do
    entry = entries(:transaction)
    entry.date = nil
    builder = StyledFormBuilder.new(:entry, entry, self, {})
    input = Nokogiri::HTML.fragment(builder.entry_date_field(:date)).at("input[type=date]")

    assert_nil input["value"]
  end

  # The drawer's date shares a form with the amount; a minimum above the
  # saved date would block saving the amount.
  test "an entry date older than the limit stays selectable" do
    old_date = Entry.min_supported_date - 3.days
    entry = entries(:transaction)
    entry.update_column(:date, old_date)
    entry.date = Date.current
    builder = StyledFormBuilder.new(:entry, entry, self, {})
    input = Nokogiri::HTML.fragment(builder.entry_date_field(:date)).at("input[type=date]")

    assert_equal old_date.iso8601, input["min"]
  end

  test "a new entry gets the usual lower bound even with an old date typed in" do
    builder = StyledFormBuilder.new(:entry, Entry.new(date: Entry.min_supported_date - 3.days), self, {})
    input = Nokogiri::HTML.fragment(builder.entry_date_field(:date)).at("input[type=date]")

    assert_equal (Entry.min_supported_date + 1.day).iso8601, input["min"]
  end

  test "a past-only entry date keeps a saved future date selectable" do
    travel_to Time.zone.local(2026, 5, 6, 12) do
      entry = entries(:valuation)
      entry.update_column(:date, Date.new(2026, 6, 1))
      builder = StyledFormBuilder.new(:entry, entry, self, {})
      input = Nokogiri::HTML.fragment(builder.entry_date_field(:date, past_only: true)).at("input[type=date]")

      assert_equal "2026-06-01", input["max"]
    end
  end

  test "a virtual date attribute widens the bounds by the date it shows" do
    travel_to Time.zone.local(2026, 5, 6, 12) do
      vehicle = accounts(:vehicle).accountable
      anchor = Entry.min_supported_date - 2.days
      builder = StyledFormBuilder.new(:vehicle, vehicle, self, {})
      input = Nokogiri::HTML.fragment(builder.entry_date_field(:purchase_date, value: anchor, past_only: true)).at("input[type=date]")

      assert_equal anchor.iso8601, input["min"]
      assert_equal "2026-05-06", input["max"]
    end
  end

  test "a sync start date field stops at today unless a later date is saved" do
    travel_to Time.zone.local(2026, 5, 6, 12) do
      fresh = StyledFormBuilder.new(:connection, Struct.new(:sync_start_date).new(nil), self, {})
      assert_equal "2026-05-06", Nokogiri::HTML.fragment(fresh.sync_start_date_field).at("input")["max"]

      saved = Struct.new(:sync_start_date, :persisted?).new(Date.new(2026, 7, 1), true)
      builder = StyledFormBuilder.new(:connection, saved, self, {})
      assert_equal "2026-07-01", Nokogiri::HTML.fragment(builder.sync_start_date_field).at("input")["max"]
    end
  end

  test "an entry date field keeps an explicit min, also as a string key" do
    builder = StyledFormBuilder.new(:entry, Entry.new, self, {})
    input = Nokogiri::HTML.fragment(builder.entry_date_field(:date, "min" => "2020-01-01")).at("input[type=date]")

    assert_equal "2020-01-01", input["min"]
  end

  test "an entry date field stays blank when blank means unchanged" do
    builder = StyledFormBuilder.new(:bulk_update, nil, self, {})
    input = Nokogiri::HTML.fragment(builder.entry_date_field(:date, value: nil)).at("input[type=date]")

    assert_nil input["value"]
  end

  test "a decimal field is a money field without symbol or currency, shown with its step's decimals" do
    builder = StyledFormBuilder.new(:family, nil, self, {})
    field = Nokogiri::HTML.fragment(builder.decimal_field(:threshold, label: "Threshold", value: 0.8, in: 0..1, step: 0.05, auto_submit: true))
    container = field.at("[data-controller='money-field']")
    input = field.at("input[name='family[threshold]']")

    assert_equal "text", input["type"]
    assert_equal "decimal", input["inputmode"]
    assert_equal "0.80", input["value"]
    assert_equal "0", container["data-money-field-min-value"]
    assert_equal "1", container["data-money-field-max-value"]
    assert_equal "change", input["data-autosubmit-trigger-event"]
    assert_nil field.at("select")
    assert_includes field.at("[data-money-field-target='symbol']")["class"].split, "hidden"
    # A pasted plain decimal is read as typed, not by the statement paste parser.
    assert_equal "false", container["data-money-field-paste-hint-value"]
  end

  test "a decimal field without a step keeps every decimal of the value" do
    builder = StyledFormBuilder.new(:trade, nil, self, {})
    field = Nokogiri::HTML.fragment(builder.decimal_field(:qty, label: "Quantity", value: 0.000063))

    assert_equal "0.000063", field.at("input[name='trade[qty]']")["value"]
    assert_equal "any", field.at("input[name='trade[qty]']")["step"]
  end

  test "a decimal field keeps a saved value's decimals beyond its step" do
    builder = StyledFormBuilder.new(:loan, nil, self, {})
    field = Nokogiri::HTML.fragment(builder.decimal_field(:insurance_rate, label: "Insurance", value: BigDecimal("0.1234"), step: 0.005))

    assert_equal "0.1234", field.at("input[name='loan[insurance_rate]']")["value"]
    assert_equal "4", field.at("[data-controller='money-field']")["data-money-field-min-precision-value"]

    rate = Nokogiri::HTML.fragment(builder.decimal_field(:rate, label: "Rate", value: "7.2525", step: 0.005))
    assert_equal "7.2525", rate.at("input[name='loan[rate]']")["value"]
    assert_equal "4", rate.at("[data-controller='money-field']")["data-money-field-min-precision-value"]
  end

  test "a decimal field is written with the language's decimal separator" do
    I18n.with_locale(:de) do
      builder = StyledFormBuilder.new(:loan, nil, self, {})
      field = Nokogiri::HTML.fragment(builder.decimal_field(:interest_rate, label: "Zins", value: 6, step: 0.005))

      # Written with a dot, which a submit without JavaScript reads right; the
      # field shows it with the comma once it connects.
      assert_equal "6.000", field.at("input[name='loan[interest_rate]']")["value"]
      assert_equal ",", field.at("[data-controller='money-field']")["data-money-field-separator-value"]
      assert_equal ".", field.at("[data-controller='money-field']")["data-money-field-delimiter-value"]
    end
  end

  test "a decimal field falls back to the dot where the language's separator cannot be parsed" do
    I18n.with_locale(:fa) do
      builder = StyledFormBuilder.new(:loan, nil, self, {})
      field = Nokogiri::HTML.fragment(builder.decimal_field(:interest_rate, label: "Rate", value: 6, step: 0.005))

      assert_equal "6.000", field.at("input[name='loan[interest_rate]']")["value"]
      assert_equal ".", field.at("[data-controller='money-field']")["data-money-field-separator-value"]
      assert_equal ",", field.at("[data-controller='money-field']")["data-money-field-delimiter-value"]
    end
  end

  test "a decimal field keeps more than ten decimals of a saved value" do
    builder = StyledFormBuilder.new(:trade, nil, self, {})
    field = Nokogiri::HTML.fragment(builder.decimal_field(:qty, label: "Quantity", value: BigDecimal("0.123456789012345678"), step: 0.005))

    assert_equal "0.123456789012345678", field.at("input[name='trade[qty]']")["value"]
    assert_equal "18", field.at("[data-controller='money-field']")["data-money-field-min-precision-value"]
  end

  test "a decimal field without bounds is not held to the money cap" do
    builder = StyledFormBuilder.new(:trade, nil, self, {})
    field = Nokogiri::HTML.fragment(builder.decimal_field(:qty, label: "Quantity", value: 500_000_000_000_000))
    container = field.at("[data-controller='money-field']")

    assert_equal "500000000000000", field.at("input[name='trade[qty]']")["value"]
    assert_equal "9007199254740991", container["data-money-field-max-value"]
    assert_equal "-9007199254740991", container["data-money-field-min-value"]
  end

  test "a saved amount is written with a dot and its currency's separator for display" do
    builder = StyledFormBuilder.new(:entry, Entry.new(amount: 12.5, currency: "EUR"), self, {})
    field = Nokogiri::HTML.fragment(builder.money_field(:amount, label: "Amount"))

    assert_equal "12.50", field.at("input[name='entry[amount]']")["value"]
    assert_equal ",", field.at("[data-controller~='money-field']")["data-money-field-separator-value"]
  end

  test "a money field has the calculator unless the caller turns it off" do
    with = Nokogiri::HTML.fragment(money_builder.money_field(:amount, label: "Amount"))
    assert with.at("[data-money-field-target=toggle]"), "expected the calculator button"
    assert with.at("[data-money-field-target=operators]"), "expected the operator row"

    without = Nokogiri::HTML.fragment(money_builder.money_field(:amount, label: "Rate", calculator: false))
    assert without.at("[data-money-field-target=amount]"), "expected the amount input"
    assert_nil without.at("[data-money-field-target=toggle]")
    assert_nil without.at("[data-money-field-target=operators]")
    assert_nil without.at("[data-money-field-target=preview]")
    # The controller is told by the server, not only by a test's script.
    controller = without.at("[data-controller~=money-field]")
    assert_equal "false", controller["data-money-field-calculator-value"]
    refute_empty controller["data-money-field-rejected-number-hint-value"].to_s
  end

  test "a field without the calculator words its bounds as a number" do
    with = Nokogiri::HTML.fragment(money_builder.money_field(:amount, label: "Amount", min: 1, max: 9)).at("[data-controller~=money-field]")
    assert_equal "Enter an amount of at most 9.", with["data-money-field-max-message-value"]

    without = Nokogiri::HTML.fragment(money_builder.money_field(:amount, label: "Rate", calculator: false, min: 1, max: 9))
                            .at("[data-controller~=money-field]")
    assert_equal "Enter a number of at most 9.", without["data-money-field-max-message-value"]
    assert_equal "Enter a number of at least 1.", without["data-money-field-min-message-value"]
  end

  test "a money field rounds to the currency's precision by default" do
    usd = Money::Currency.new("USD")

    assert_equal "3.22", @builder.money_field_text(BigDecimal("3.224201"), usd)
    assert_equal "3.2242", @builder.money_field_text(BigDecimal("3.224201"), usd, precision: 4)
    assert_equal "0.00", @builder.money_field_text(0, usd)
    assert_nil @builder.money_field_text(nil, usd)
  end

  test "a step any money field keeps every stored decimal" do
    usd = Money::Currency.new("USD")

    assert_equal "3.224201", @builder.money_field_text(BigDecimal("3.224201"), usd, step: "any")
    assert_equal "150.00", @builder.money_field_text(BigDecimal("150"), usd, step: "any")
    assert_equal "-0.000002891", @builder.money_field_text(BigDecimal("-0.000002891"), usd, step: "any")
    assert_equal "1500", @builder.money_field_text(BigDecimal("1500"), Money::Currency.new("JPY"), step: "any")
    assert_equal "12.50", @builder.money_field_text(Money.new(12.5, "USD"), usd, step: "any")
    assert_equal "1.23", @builder.money_field_text(BigDecimal("1.23456"), usd, step: "any", precision: 2)
  end

  test "money_field_text rounds a fixed precision as a decimal and keeps min_precision" do
    usd = Money::Currency.new("USD")

    assert_equal "99999999999999.99", @builder.money_field_text(BigDecimal("99999999999999.99"), usd)
    assert_equal "0.13", @builder.money_field_text(BigDecimal("0.125"), usd)
    assert_equal "1.2346", @builder.money_field_text(BigDecimal("1.23456"), usd, min_precision: 4)
  end

  test "blank_zero leaves a zero money field empty" do
    usd = Money::Currency.new("USD")

    assert_nil @builder.money_field_text(BigDecimal("0"), usd, step: "any", blank_zero: true)
    assert_equal "9.95", @builder.money_field_text(BigDecimal("9.95"), usd, step: "any", blank_zero: true)
  end

  private
    def money_builder
      StyledFormBuilder.new(:transaction, Transaction.new, self, {})
    end
end
