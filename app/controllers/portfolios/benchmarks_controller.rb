# Sets or clears the security the family's portfolio return is compared
# against. A family-wide setting, so only a family admin may change it, as with
# the family's other settings.
class Portfolios::BenchmarksController < ApplicationController
  before_action :require_preview_features!
  before_action :require_admin!

  def update
    security = resolve_security

    if security.nil?
      redirect_back_or_to portfolio_path, alert: t(".invalid")
    else
      Current.family.with_lock do
        Current.family.benchmarks.find_or_create_by!(security: security).make_primary!
      end
      BenchmarkPricesImportJob.perform_later(Current.family)
      redirect_back_or_to portfolio_path, notice: t(".success", name: security.name.presence || security.ticker)
    end
  rescue ActiveRecord::RecordInvalid
    redirect_back_or_to portfolio_path, alert: t(".invalid")
  end

  def destroy
    Current.family.with_lock do
      Current.family.benchmarks.where(primary: true).update_all(primary: false, updated_at: Time.current)
    end
    redirect_back_or_to portfolio_path, notice: t(".success")
  end

  private
    def require_admin!
      return if Current.user.admin?

      redirect_back_or_to portfolio_path, alert: t("portfolios.benchmarks.unauthorized")
    end

    # The value the securities combobox submits ("TICKER|MIC|provider"),
    # resolved as the trade form resolves it. A cash position is not an index,
    # and an offline security has no prices to draw: the resolver falls back
    # to one for a ticker no provider found, so that counts as not found.
    def resolve_security
      parsed = Security.parse_combobox_id(params.dig(:benchmark, :ticker))
      return nil if parsed[:ticker].blank?

      security = Security::Resolver.new(
        parsed[:ticker],
        exchange_operating_mic: parsed[:exchange_operating_mic],
        country_code: Current.family.country,
        price_provider: parsed[:price_provider]
      ).resolve

      security unless security.nil? || security.cash? || security.offline?
    end
end
