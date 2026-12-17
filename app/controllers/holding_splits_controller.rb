# Stock splits entered by hand from a holding's drawer. A split is a fact about
# the security, which every family on the instance shares, so a change here
# rebuilds the holdings of every account that holds it. That is why only a
# super admin may write; everyone else sees the list read-only.
#
# Only manual rows are changed or deleted here. A provider's split is
# corrected by entering a manual one on the same ex-date, which replaces it.
class HoldingSplitsController < ApplicationController
  before_action :set_holding
  before_action :require_super_admin!
  before_action :set_split, only: %i[update destroy]

  def create
    entry = Security::Split::ManualEntry.new(split_params)

    if entry.record_for(@holding.security)
      redirect_to_holdings notice: t(".success")
    else
      redirect_to_holdings alert: entry.errors.full_messages.to_sentence
    end
  end

  def update
    entry = Security::Split::ManualEntry.new(split_params)

    if entry.revise(@split)
      redirect_to_holdings notice: t(".success")
    else
      redirect_to_holdings alert: entry.errors.full_messages.to_sentence
    end
  end

  def destroy
    @split.remove!
    redirect_to_holdings notice: t(".success")
  end

  private
    def set_holding
      @holding = Current.family.holdings
                   .joins(:account)
                   .merge(Account.accessible_by(Current.user))
                   .find(params[:holding_id])
    end

    def require_super_admin!
      return if Current.user.super_admin?

      redirect_to_holdings alert: t("holding_splits.not_permitted")
    end

    def set_split
      @split = @holding.security.splits.find(params[:id])
      redirect_to_holdings alert: t("holding_splits.provider_split") unless @split.manual?
    end

    def split_params
      params.require(:security_split).permit(:ex_date, :numerator, :denominator)
    end

    def redirect_to_holdings(**flash)
      redirect_to account_path(@holding.account, tab: "holdings"), **flash
    end
end
