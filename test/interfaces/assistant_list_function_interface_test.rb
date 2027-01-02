require "test_helper"

# Shared checks for a paginated assistant list function. The test sets @fn and
# @family and defines list_key (the result key holding the rows) and
# create_listed_records(count) (adds that many rows to @family).
module AssistantListFunctionInterfaceTest
  extend ActiveSupport::Testing::Declarative

  test "is not in strict mode" do
    refute @fn.to_definition[:strict]
  end

  test "defaults to page 1 when page param is omitted" do
    result_with_page = @fn.call({ "page" => 1 })
    result_without_page = @fn.call

    assert_equal result_with_page[:page], result_without_page[:page]
    assert_equal result_with_page[:total_results], result_without_page[:total_results]
  end

  test "paginates correctly when there are multiple pages" do
    create_listed_records(50)

    page1 = @fn.call({ "page" => 1 })
    page2 = @fn.call({ "page" => 2 })

    assert page1[:total_pages] > 1
    assert_equal 1, page1[:page]
    assert_equal 2, page2[:page]
    assert_not_equal page1[list_key].map { |row| row[:name] }, page2[list_key].map { |row| row[:name] }
  end

  test "honors and clamps page_size" do
    create_listed_records(10)

    result = @fn.call({ "page_size" => 5 })

    assert_equal 5, result[:page_size]
    assert_equal 5, result[list_key].size
    assert_equal 1, @fn.call({ "page_size" => 0 })[:page_size]
    assert_equal 100, @fn.call({ "page_size" => 5000 })[:page_size]
  end
end
