require "test_helper"

class HoldingSplitsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @user = users(:family_admin)
    @user.update!(role: :super_admin)
    sign_in @user
    @holding = holdings(:one)
    @security = @holding.security
  end

  test "a super admin records a split" do
    assert_difference -> { @security.splits.count }, 1 do
      assert_enqueued_jobs 1, only: SecuritySplitRematerializeJob do
        post holding_splits_url(@holding), params: { security_split: { ex_date: 2.days.ago.to_date, numerator: 2, denominator: 1 } }
      end
    end

    split = @security.splits.last
    assert split.manual?
    assert_equal Rational(2, 1), split.ratio
    assert_redirected_to account_path(@holding.account, tab: "holdings")
    assert_equal I18n.t("holding_splits.create.success"), flash[:notice]
  end

  test "an invalid split is refused with the reason" do
    assert_no_difference -> { Security::Split.count } do
      post holding_splits_url(@holding), params: { security_split: { ex_date: 2.days.from_now.to_date, numerator: 2, denominator: 1 } }
    end

    assert_redirected_to account_path(@holding.account, tab: "holdings")
    assert_match I18n.t("activemodel.errors.models.security/split/manual_entry.attributes.ex_date.in_future"), flash[:alert]
  end

  test "a family admin who is not a super admin cannot write splits" do
    @user.update!(role: :admin)
    split = Security::Split.record!(security: @security, ex_date: 9.days.ago.to_date, numerator: 2, denominator: 1, source: "manual")

    assert_no_difference -> { Security::Split.count } do
      post holding_splits_url(@holding), params: { security_split: { ex_date: 2.days.ago.to_date, numerator: 2, denominator: 1 } }
    end
    patch holding_split_url(@holding, split), params: { security_split: { ex_date: split.ex_date, numerator: 5, denominator: 1 } }
    delete holding_split_url(@holding, split)

    assert_equal I18n.t("holding_splits.not_permitted"), flash[:alert]
    assert_equal Rational(2, 1), split.reload.ratio
  end

  test "updates and deletes a manual split" do
    split = Security::Split.record!(security: @security, ex_date: 9.days.ago.to_date, numerator: 2, denominator: 1, source: "manual")

    patch holding_split_url(@holding, split), params: { security_split: { ex_date: 8.days.ago.to_date, numerator: 1, denominator: 5 } }
    assert_equal I18n.t("holding_splits.update.success"), flash[:notice]
    assert_equal [ 8.days.ago.to_date, Rational(1, 5) ], [ split.reload.ex_date, split.ratio ]

    assert_enqueued_jobs 1, only: SecuritySplitRematerializeJob do
      delete holding_split_url(@holding, split)
    end
    assert_not Security::Split.exists?(split.id)
  end

  test "a provider split is neither changed nor deleted" do
    split = Security::Split.record!(security: @security, ex_date: 9.days.ago.to_date, numerator: 2, denominator: 1, source: "snaptrade")

    patch holding_split_url(@holding, split), params: { security_split: { ex_date: split.ex_date, numerator: 5, denominator: 1 } }
    assert_equal I18n.t("holding_splits.provider_split"), flash[:alert]
    delete holding_split_url(@holding, split)

    assert_equal Rational(2, 1), split.reload.ratio
    assert_equal "snaptrade", split.source
  end

  test "a split of another security can't be reached through this holding" do
    other = Security::Split.record!(security: securities(:msft), ex_date: 9.days.ago.to_date, numerator: 2, denominator: 1, source: "manual")

    delete holding_split_url(@holding, other)

    assert_response :not_found
    assert Security::Split.exists?(other.id)
  end

  test "a holding of another family can't be reached" do
    sign_in users(:sure_support_staff)

    post holding_splits_url(@holding), params: { security_split: { ex_date: 2.days.ago.to_date, numerator: 2, denominator: 1 } }

    assert_response :not_found
    assert_not @security.splits.exists?
  end

  test "the drawer lists splits for everyone and the form only for a super admin" do
    Security::Split.record!(security: @security, ex_date: Date.new(2026, 6, 10), numerator: 1, denominator: 10, source: "snaptrade")

    get holding_url(@holding)
    assert_response :success
    assert_select "#" + ActionView::RecordIdentifier.dom_id(@holding, :splits) do
      assert_select "li", 1
      assert_select "form[action=?]", holding_splits_path(@holding)
    end

    @user.update!(role: :member)
    get holding_url(@holding)
    assert_response :success
    assert_select "#" + ActionView::RecordIdentifier.dom_id(@holding, :splits) do
      assert_select "li", 1
      assert_select "form", 0
    end
  end

  test "the drawer hides the section when there is nothing to show or manage" do
    @user.update!(role: :member)

    get holding_url(@holding)

    assert_response :success
    assert_select "#" + ActionView::RecordIdentifier.dom_id(@holding, :splits), 0
  end
end
