require "test_helper"

class AccountCustomGroupTest < ActiveSupport::TestCase
  setup do
    @admin = users(:family_admin)
    @member = users(:family_member)
    @shared_full = accounts(:depository)  # full_control share with the member
    @shared_read = accounts(:credit_card) # read_only share with the member
    @unshared = accounts(:investment)     # not shared with the member
  end

  test "groups values the way the account lists do and labels them by the most common spelling" do
    @shared_full.update!(custom_group: "Savings")
    @shared_read.update!(custom_group: " savings ")
    @unshared.update!(custom_group: "Savings")
    accounts(:loan).update!(custom_group: "Business")

    groups = AccountCustomGroup.all_for(@admin)

    assert_equal [ "Business", "Savings" ], groups.map(&:name)
    assert_equal 3, groups.last.accounts.size
  end

  test "lists only accounts the user can access" do
    @unshared.update!(custom_group: "Private")
    @shared_full.update!(custom_group: "Shared")

    assert_equal [ "Shared" ], AccountCustomGroup.all_for(@member).map(&:name)
  end

  test "renames only the accounts the user may edit" do
    [ @shared_full, @shared_read, @unshared ].each { |account| account.update!(custom_group: "Savings") }
    group = AccountCustomGroup.all_for(@member).sole

    assert_equal [ @shared_full ], group.editable_accounts
    assert_equal [ @shared_read ], group.locked_accounts
    assert group.rename("  Emergency   fund ")

    assert_equal "Emergency fund", group.name
    assert_equal "Emergency fund", @shared_full.reload.custom_group
    assert_equal "Savings", @shared_read.reload.custom_group
    assert_equal "Savings", @unshared.reload.custom_group
  end

  test "merges into a group that already uses the new name" do
    @shared_full.update!(custom_group: "Rainy day")
    @unshared.update!(custom_group: "Reserve")
    group = AccountCustomGroup.all_for(@admin).find { |g| g.name == "Rainy day" }

    assert group.rename("reserve")

    assert_equal 1, AccountCustomGroup.all_for(@admin).size
  end

  test "rejects a blank or too long name and keeps the accounts unchanged" do
    @shared_full.update!(custom_group: "Savings")
    group = AccountCustomGroup.all_for(@admin).sole

    assert_not group.rename(" \u0000 ")
    assert_not group.rename("x" * (AccountGrouping::CUSTOM_GROUP_MAX_LENGTH + 1))
    assert_equal "Savings", @shared_full.reload.custom_group
    assert group.errors.any?
  end

  test "dissolving clears the field on editable accounts only" do
    @shared_full.update!(custom_group: "Savings")
    @shared_read.update!(custom_group: "Savings")
    group = AccountCustomGroup.all_for(@member).sole

    assert group.dissolve

    assert_nil @shared_full.reload.custom_group
    assert_equal "Savings", @shared_read.reload.custom_group
  end

  test "a group the user can't edit is not changed" do
    @shared_read.update!(custom_group: "Savings")
    group = AccountCustomGroup.all_for(@member).sole

    assert_not group.editable?
    assert_not group.dissolve
    assert_equal "Savings", @shared_read.reload.custom_group
  end

  test "a write the permission recheck refuses reports failure" do
    @shared_full.update!(custom_group: "Savings")
    group = AccountCustomGroup.all_for(@member).sole
    AccountShare.find_by!(account: @shared_full, user: @member).update!(permission: "read_only")

    assert_not group.rename("Renamed")
    assert_equal "Savings", group.name
    assert group.errors.any?
    assert_not group.dissolve
    assert_equal "Savings", @shared_full.reload.custom_group
  end

  test "never touches another family's accounts with the same value" do
    other = families(:empty).accounts.create!(
      name: "Elsewhere", balance: 10, currency: "EUR", accountable: Depository.new,
      custom_group: "Savings", owner: users(:empty)
    )
    assert_not_equal @admin.family, other.family
    @shared_full.update!(custom_group: "Savings")

    AccountCustomGroup.all_for(@admin).sole.rename("Renamed")

    assert_equal "Savings", other.reload.custom_group
  end

  test "finds a group by its token and raises for an unknown one" do
    @shared_full.update!(custom_group: "Сбережения")
    group = AccountCustomGroup.all_for(@admin).sole

    assert_equal "Сбережения", AccountCustomGroup.find_for(@admin, group.token).name
    assert_raises(ActiveRecord::RecordNotFound) { AccountCustomGroup.find_for(@admin, "nope") }
  end

  test "renaming expires the cached account lists" do
    @shared_full.update!(custom_group: "Savings")
    version = @admin.family.accounts_status_version

    travel 1.minute do
      AccountCustomGroup.all_for(@admin).sole.rename("Renamed")
    end

    assert_not_equal version, @admin.family.reload.accounts_status_version
  end
end
