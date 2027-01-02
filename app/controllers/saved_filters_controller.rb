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
    "reconcile_status" => "reconcile_status",
    "amount" => "amount",
    "amount_operator" => "amount",
    "start_date" => "date",
    "end_date" => "date"
  }.freeze

  def index
    @saved_filters = Current.user.saved_filters.alphabetically
    @current_filters = SavedFilter.filters_from(params.fetch(:q, {}))
    @return_to = return_to_path
  end

  def new
    filters = SavedFilter.filters_from(params.fetch(:q, {}))
    @saved_filter = Current.user.saved_filters.new(filters: filters, date_range: suggested_date_range(filters))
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
    elsif params[:page] == "reports"
      q, ignored = @saved_filter.query_for(:reports)
      path = reports_path_for(q)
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

    # A page may suggest the range (Reports suggests the running month or
    # year it shows); otherwise dates make it fixed.
    def suggested_date_range(filters)
      return params[:date_range] if params[:date_range].in?(SavedFilter::DATE_RANGES)

      filters.key?("start_date") || filters.key?("end_date") ? "fixed" : "none"
    end

    # Reports picks its period with its own tabs. A running month or year
    # opens the matching tab, other ranges a custom one, and a filter without
    # dates keeps the period the report was showing.
    def reports_path_for(q)
      filter = q.except("start_date", "end_date")
      period = case @saved_filter.date_range
      when "current_month" then { period_type: :monthly }
      when "current_year" then { period_type: :ytd }
      when "none" then reports_current_period
      else { period_type: :custom, start_date: q["start_date"], end_date: q["end_date"] }
      end

      reports_path(**period.compact_blank, q: filter.presence)
    end

    def reports_current_period
      period_type = params[:period_type].to_s
      return {} unless ReportsController::PERIOD_TYPES.include?(period_type)

      { period_type: period_type, start_date: params[:start_date], end_date: params[:end_date] }
    end

    def ignored_labels(keys)
      labels = keys.filter_map { |key| FILTER_LABEL_KEYS[key] }.uniq
        .map { |key| t("transactions.search.filters.#{key}") }
      labels << t(".search") if keys.include?("search")
      labels.to_sentence
    end
end
