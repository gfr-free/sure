require "test_helper"

# Shared checks for an assistant function that creates a named, coloured
# record (categories, tags). The test sets @fn.
module AssistantCreateFunctionInterfaceTest
  extend ActiveSupport::Testing::Declarative

  test "soft error when name is blank" do
    result = @fn.call("name" => "")

    assert_equal false, result[:success]
    assert_equal "name_required", result[:error]
  end

  test "soft error when name is whitespace only" do
    result = @fn.call("name" => "   ")

    assert_equal false, result[:success]
    assert_equal "name_required", result[:error]
  end

  test "soft error when color format is invalid" do
    result = @fn.call("name" => "Bad Color", "color" => "not-a-color")

    assert_equal false, result[:success]
    assert_equal "validation_failed", result[:error]
  end
end
