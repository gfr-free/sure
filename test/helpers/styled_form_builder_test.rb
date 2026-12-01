require "test_helper"

class StyledFormBuilderTest < ActionView::TestCase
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
  test "a money field has the calculator unless the caller turns it off" do
    with = Nokogiri::HTML.fragment(money_builder.money_field(:amount, label: "Amount"))
    assert with.at("[data-money-field-target=toggle]"), "expected the calculator button"
    assert with.at("[data-money-field-target=operators]"), "expected the operator row"

    without = Nokogiri::HTML.fragment(money_builder.money_field(:amount, label: "Rate", calculator: false))
    assert without.at("[data-money-field-target=amount]"), "expected the amount input"
    assert_nil without.at("[data-money-field-target=toggle]")
    assert_nil without.at("[data-money-field-target=operators]")
    assert_nil without.at("[data-money-field-target=preview]")
  end

  private
    def money_builder
      StyledFormBuilder.new(:transaction, Transaction.new, self, {})
    end
end
