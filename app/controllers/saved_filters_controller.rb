class SavedFiltersController < ApplicationController
  include StreamExtensions

  before_action :set_saved_filter, only: %i[edit update destroy apply]

  FILTER_LABEL_KEYS = {
    "accounts" => "account",
    "account_ids" => "account",
    "active_accounts_only" => "account",
    "categories" => "category",
    "merchants" => "merchant",
    "tags" => "tag",
    "types" => "type",
    "status" => "status",
    "ai_status" => "ai",
    "attachment_status" => "attachment",
    "reconcile_status" => "reconcile_status"
  }.freeze

  def index
    @saved_filters = Current.user.saved_filters.alphabetically
    @current_filters = SavedFilter.filters_from(params.fetch(:q, {}))
    @return_to = return_to_path
  end

  def new
    filters = SavedFilter.filters_from(params.fetch(:q, {}))
    @saved_filter = Current.user.saved_filters.new(
      filters: filters,
      date_range: filters.key?("start_date") || filters.key?("end_date") ? "fixed" : "none"
    )
    @return_to = return_to_path
  end

  def create
    @saved_filter = Current.user.saved_filters.new(saved_filter_params)
    @saved_filter.filters = SavedFilter.filters_from(params.fetch(:q, {}))
    @return_to = return_to_path

    if save_saved_filter
      frame_redirect_to @return_to, notice: t(".created", name: @saved_filter.name)
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @current_filters = SavedFilter.filters_from(params.fetch(:q, {}))
    @return_to = return_to_path
  end

  def update
    @saved_filter.assign_attributes(saved_filter_params)
    @saved_filter.filters = SavedFilter.filters_from(params.fetch(:q, {})) if params[:replace_filters] == "1"
    @return_to = return_to_path

    if save_saved_filter
      frame_redirect_to @return_to, notice: t(".updated", name: @saved_filter.name)
    else
      @current_filters = SavedFilter.filters_from(params.fetch(:q, {}))
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @saved_filter.destroy!
    frame_redirect_to return_to_path, notice: t(".deleted", name: @saved_filter.name)
  end

  # Opens the page the filter was picked on with the saved search applied.
  def apply
    if params[:account_id].present?
      account = Current.user.accessible_accounts.find(params[:account_id])
      exclude = account.manual? ? [] : %w[reconcile_status]
      q, ignored = @saved_filter.query_for(:account, exclude: exclude)
      path = account_path(account, tab: "activity", q: q)
    elsif params[:merchant_id].present?
      merchant = Current.family.available_merchants_for(Current.user).find(params[:merchant_id])
      q, ignored = @saved_filter.query_for(:merchant)
      path = merchant_path(merchant, q: q)
    else
      q, ignored = @saved_filter.query_for(:transactions)
      path = transactions_path(q: q)
    end

    if ignored.any?
      redirect_to path, notice: t(".ignored", name: @saved_filter.name, filters: ignored_labels(ignored))
    else
      redirect_to path
    end
  end

  private
    # The unique index also guards two saves racing past the name validation.
    def save_saved_filter
      @saved_filter.save
    rescue ActiveRecord::RecordNotUnique
      @saved_filter.errors.add(:name, :taken)
      false
    end

    def set_saved_filter
      @saved_filter = Current.user.saved_filters.find(params[:id])
    end

    def saved_filter_params
      params.require(:saved_filter).permit(:name, :date_range)
    end

    def return_to_path
      url_from(params[:return_to]) || transactions_path
    end

    def ignored_labels(keys)
      keys.filter_map { |key| FILTER_LABEL_KEYS[key] }.uniq
        .map { |key| t("transactions.search.filters.#{key}") }
        .to_sentence
    end
end
