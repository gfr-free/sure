# frozen_string_literal: true

class Api::V1::AccountsController < Api::V1::BaseController
  include Pagy::Backend

  UPDATABLE_FIELDS = %i[name institution_name institution_domain exclude_from_reports logo].freeze

  # Ensure proper scope authorization for read access
  before_action :ensure_read_scope, only: %i[index show forecast]
  before_action :ensure_write_scope, only: :update
  # The forecast is a preview feature on the web and in the assistant too.
  before_action :require_preview_features_for_api, only: :forecast
  # The typed readers raise a 422 that the catch-all rescues below would turn
  # into a 500, so they run here.
  before_action :set_search, only: %i[index show forecast]

  def index
    @per_page = safe_per_page_param

    @pagy, @accounts = pagy(
      accounts_scope.alphabetically,
      page: safe_page_param,
      limit: @per_page
    )

    render :index
  rescue => e
    Rails.logger.error "AccountsController#index error: #{e.message}"
    Rails.logger.error e.backtrace.join("\n")

    render json: {
      error: "internal_server_error",
      message: "An unexpected error occurred"
    }, status: :internal_server_error
  end

  def show
    return render_account_not_found unless valid_uuid?(params[:id])

    @account = accounts_scope.find(params[:id])

    render :show
  rescue ActiveRecord::RecordNotFound
    render_account_not_found
  rescue => e
    Rails.logger.error "AccountsController#show error: #{e.message}"
    Rails.logger.error e.backtrace.join("\n")

    render json: {
      error: "internal_server_error",
      message: "An unexpected error occurred"
    }, status: :internal_server_error
  end

  # What is left in the account after its expected payments (Account::Forecast).
  # `until` (YYYY-MM-DD) replaces the default window: up to the next declared
  # payday, else 30 days.
  def forecast
    unless valid_uuid?(params[:id])
      render json: { error: "not_found", message: "Account not found" }, status: :not_found
      return
    end

    @account = accounts_scope.find(params[:id])

    unless Account::Forecast.forecastable?(@account)
      render json: {
        error: "not_forecastable",
        message: "Forecasts are available for asset accounts whose money is available immediately"
      }, status: :unprocessable_entity
      return
    end

    until_date = parse_until_param
    return if performed?

    @forecast = Account::Forecast.for_account(@account, user: current_resource_owner, until_date: until_date)

    render :forecast
  rescue ActiveRecord::RecordNotFound
    render json: { error: "not_found", message: "Account not found" }, status: :not_found
  rescue => e
    Rails.logger.error "AccountsController#forecast error: #{e.message}"
    Rails.logger.error e.backtrace.join("\n")

    render json: {
      error: "internal_server_error",
      message: "An unexpected error occurred"
    }, status: :internal_server_error
  end

  # Updates the details the account form edits: name, institution and icon.
  # Balance, currency and type are left to the app, where changing them
  # restates the account's history.
  def update
    @account = accessible_accounts.find_by(id: params[:id]) if valid_uuid?(params[:id])
    return render_account_not_found unless @account
    return unless require_api_account_permission!(@account)

    # params.expect drops an array or object given for one of these scalar
    # fields; the rest of the request must not then save without it.
    permitted = account_update_params
    dropped = UPDATABLE_FIELDS.find { |field| params[:account].key?(field) && !permitted.key?(field) }
    return render_validation_error("#{dropped} must be a single value, not a list or an object") if dropped

    attributes = account_update_params.except(:logo)
    if attributes.key?(:exclude_from_reports)
      # Rails casts any string it does not recognise to true, so a malformed
      # value would hide the account from reports instead of failing.
      attributes[:exclude_from_reports] = boolean_filter_param(:exclude_from_reports, within: :account)
    end

    logo = account_update_params[:logo]
    if account_update_params.key?(:logo) && !logo.is_a?(ActionDispatch::Http::UploadedFile)
      return render_validation_error("logo must be a file uploaded as multipart/form-data")
    end

    saved = Account.transaction do
      # Reloaded under a row lock before assigning, so concurrent requests apply
      # one after the other and each locks only what it changed.
      @account.lock!
      @account.assign_attributes(attributes)
      if logo
        # Assigned rather than attached, so it is stored only if the save passes.
        @account.logo = logo
        # An uploaded logo is meant to be seen, so it takes over from Brandfetch,
        # and the fetch a new domain would queue must not replace it.
        @account.logo_selection = :automatic
        @account.logo_chosen = true
      end
      next false unless @account.save

      # Locks what the save changed, as the account form does, so a provider
      # sync does not overwrite it.
      @account.lock_saved_attributes!
      true
    end

    if saved
      render :show
    else
      render_validation_error(@account.errors.full_messages.to_sentence, @account.errors.full_messages)
    end
  end

  private

    def parse_until_param
      return nil if params[:until].blank?

      today = Account.liquidity_today_for(@account.family)
      date = Date.iso8601(params[:until].to_s)

      if date < today || date > today + Account::Forecast::MAX_HORIZON_DAYS
        render json: {
          error: "invalid_until",
          message: "until must be between today and #{Account::Forecast::MAX_HORIZON_DAYS} days from today"
        }, status: :unprocessable_entity
        return nil
      end

      date
    rescue Date::Error
      render json: { error: "invalid_until", message: "until must be a date (YYYY-MM-DD)" }, status: :unprocessable_entity
      nil
    end

    def ensure_write_scope
      authorize_scope!(:write)
    end

    def account_update_params
      @account_update_params ||= params.expect(account: UPDATABLE_FIELDS)
    end

    def accessible_accounts
      current_resource_owner.family.accounts.accessible_by(current_resource_owner)
    end

    def render_account_not_found
      render json: {
        error: "not_found",
        message: "Account not found"
      }, status: :not_found
    end

    def set_search
      @search = Account::Search.new(
        current_resource_owner.family.accounts.accessible_by(current_resource_owner),
        filters: { include_disabled: boolean_filter_param(:include_disabled) }
      )
    end

    def accounts_scope
      @search.accounts_scope.includes(:accountable, account_providers: :provider)
    end
end
