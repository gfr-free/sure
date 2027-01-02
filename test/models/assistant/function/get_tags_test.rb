require "test_helper"

class Assistant::Function::GetTagsTest < ActiveSupport::TestCase
  include AssistantListFunctionInterfaceTest

  setup do
    @user = users(:family_admin)
    @family = @user.family
    @fn = Assistant::Function::GetTags.new(@user)
  end

  test "to_definition returns correct name and description" do
    definition = @fn.to_definition
    assert_equal "get_tags", definition[:name]
    assert_not_empty definition[:description]
    assert_equal "object", definition[:params_schema][:type]
  end

  test "returns paginated tags sorted alphabetically" do
    result = @fn.call({ "page" => 1 })

    assert_kind_of Array, result[:tags]
    assert_equal 1, result[:page]
    assert result[:total_results] >= result[:tags].size
    assert result[:total_pages] >= 1
    assert_equal Assistant::Function::GetTags.default_page_size, result[:page_size]

    names = result[:tags].map { |t| t[:name] }
    assert_equal names.sort, names
  end

  test "each tag includes id, name, and color" do
    result = @fn.call({ "page" => 1 })
    result[:tags].each do |t|
      assert t[:id].present?
      assert t[:name].present?
      assert t[:color].present?
    end
  end

  test "scopes to the user's family" do
    other_family = Family.create!(name: "Other", currency: "USD", locale: "en", country: "US", timezone: "UTC")
    other_family.tags.create!(name: "Foreign Tag")

    result = @fn.call({ "page" => 1 })
    tag_names = result[:tags].map { |t| t[:name] }
    assert_not_includes tag_names, "Foreign Tag"
  end

  private
    def list_key = :tags

    def create_listed_records(count)
      count.times { |i| @family.tags.create!(name: "ListedTag#{format('%02d', i)}") }
    end
end
