# Renames or dissolves one of the user's custom account groups (the free-text
# custom group field), see AccountCustomGroup.
class Settings::AccountGroupsController < ApplicationController
  include StreamExtensions

  before_action :require_preview_features!
  before_action :set_group
  before_action :require_editable_group

  def edit
  end

  def update
    # The rename dialog lives in the modal frame: a rejected name re-renders
    # it there, a success leaves the frame with a full-page visit.
    if @group.rename(params.dig(:account_group, :name))
      frame_redirect_to settings_appearance_path, notice: t(".success", name: @group.name)
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @group.dissolve
      redirect_to settings_appearance_path, notice: t(".success", name: @group.name)
    else
      redirect_to settings_appearance_path, alert: t("accounts.not_authorized")
    end
  end

  private
    def set_group
      @group = AccountCustomGroup.find_for(Current.user, params[:id])
    end

    # A group whose accounts are all shared without full access is listed,
    # but can't be changed.
    def require_editable_group
      return if @group.editable?

      redirect_to settings_appearance_path, alert: t("accounts.not_authorized")
    end
end
