require "application_system_test_case"

class HoldingSplitsTest < ApplicationSystemTestCase
  setup do
    sign_in @user = users(:family_admin)
    @user.update!(role: :super_admin, show_sidebar: false, show_ai_sidebar: false)

    @holding = holdings(:one)
  end

  test "a super admin records a split in the drawer and deletes it after confirming" do
    visit holding_path(@holding)
    find("summary", text: /#{Regexp.escape(I18n.t("holdings.show.splits"))}/i).click

    within "##{ActionView::RecordIdentifier.dom_id(@holding, :splits)}" do
      find("summary", text: I18n.t("holdings.splits.add")).click
      fill_in I18n.t("holdings.splits.ex_date_label"), with: 3.days.ago.to_date
      fill_in I18n.t("holdings.splits.numerator_label"), with: 2
      fill_in I18n.t("holdings.splits.denominator_label"), with: 1
      click_button I18n.t("holdings.splits.add")
    end

    assert_current_path account_path(@holding.account, tab: "holdings")
    assert_text I18n.t("holding_splits.create.success")

    split = @holding.security.splits.sole
    assert_equal Rational(2, 1), split.ratio
    assert split.manual?

    visit holding_path(@holding)
    within("##{ActionView::RecordIdentifier.dom_id(split)}") do
      find("summary").click
      click_on I18n.t("holdings.splits.delete")
    end

    within "#confirm-dialog" do
      assert_text I18n.t("holdings.splits.delete_confirm_title")
      find("button[value=confirm]").click
    end

    assert_current_path account_path(@holding.account, tab: "holdings")
    assert_not Security::Split.exists?(split.id)
  end
end
