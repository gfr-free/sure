require "test_helper"

class ApplicationRecordTest < ActiveSupport::TestCase
  test "data_version changes with each update and removal, also on a reused association" do
    family = families(:dylan_family)
    categories = family.categories
    before = categories.data_version

    assert_equal before, categories.data_version, "stable while nothing changes"

    category = categories.first
    category.touch
    after_update = categories.data_version
    assert_not_equal before, after_update

    category.destroy!
    assert_not_equal after_update, categories.data_version
  end

  test "data_version of an empty scope" do
    assert_equal "0-", Category.where(id: nil).data_version
    assert_equal "0-", Category.none.data_version
  end
end
