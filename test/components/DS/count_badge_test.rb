require "test_helper"

class DS::CountBadgeTest < ViewComponent::TestCase
  test "renders the count as a decorative inverse chip" do
    render_inline(DS::CountBadge.new(count: 3, class: "absolute top-1 right-1"))

    assert_selector "span.bg-inverse.text-inverse.absolute[aria-hidden='true']", text: "3"
  end

  test "caps the number at max" do
    render_inline(DS::CountBadge.new(count: 12))

    assert_selector "span", text: "9+"
  end

  test "renders nothing for zero" do
    render_inline(DS::CountBadge.new(count: 0))

    assert_no_selector "span"
  end
end
