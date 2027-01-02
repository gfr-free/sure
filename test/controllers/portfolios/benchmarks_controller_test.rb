require "test_helper"

class Portfolios::BenchmarksControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @admin = users(:family_admin)
    @family = @admin.family
    @security = securities(:aapl)
    enable_preview(@admin)
    sign_in @admin
  end

  test "an admin sets the family's benchmark and its prices are fetched" do
    assert_enqueued_with(job: BenchmarkPricesImportJob, args: [ @family ]) do
      patch portfolio_benchmark_path, params: { benchmark: { ticker: "AAPL|XNAS" } }
    end

    assert_redirected_to portfolio_path
    assert_equal @security, @family.reload.benchmark_security
    assert_equal I18n.t("portfolios.benchmarks.update.success", name: @security.name), flash[:notice]
  end

  test "a blank choice changes nothing" do
    @family.benchmarks.create!(security: @security, primary: true)

    assert_no_enqueued_jobs do
      patch portfolio_benchmark_path, params: { benchmark: { ticker: "" } }
    end

    assert_equal @security, @family.reload.benchmark_security
    assert_equal I18n.t("portfolios.benchmarks.update.invalid"), flash[:alert]
  end

  test "a cash position cannot be a benchmark" do
    cash = Security.create!(ticker: "CASH-BENCH", name: "Cash", kind: "cash", offline: true)

    patch portfolio_benchmark_path, params: { benchmark: { ticker: cash.ticker } }

    assert_nil @family.reload.benchmark_security
    assert_equal I18n.t("portfolios.benchmarks.update.invalid"), flash[:alert]
  end

  # The resolver falls back to an offline row for a ticker no provider knows,
  # which would never get prices.
  test "a ticker no provider finds is refused" do
    Security::Resolver.any_instance.stubs(:resolve).returns(Security.new(ticker: "NOSUCH", offline: true))

    assert_no_enqueued_jobs do
      patch portfolio_benchmark_path, params: { benchmark: { ticker: "NOSUCH" } }
    end

    assert_nil @family.reload.benchmark_security
    assert_equal I18n.t("portfolios.benchmarks.update.invalid"), flash[:alert]
  end

  test "an admin stops comparing" do
    @family.benchmarks.create!(security: @security, primary: true)

    delete portfolio_benchmark_path

    assert_redirected_to portfolio_path
    assert_nil @family.reload.benchmark_security
  end

  # A family-wide setting: a member sees the comparison but cannot change it.
  test "a member can neither set nor clear the benchmark" do
    member = users(:family_member)
    enable_preview(member)
    sign_in member
    @family.benchmarks.create!(security: @security, primary: true)

    patch portfolio_benchmark_path, params: { benchmark: { ticker: "MSFT|XNAS" } }
    assert_equal @security, @family.reload.benchmark_security
    assert_equal I18n.t("portfolios.benchmarks.unauthorized"), flash[:alert]

    delete portfolio_benchmark_path
    assert_equal @security, @family.reload.benchmark_security
  end

  test "is preview-gated like the portfolio page" do
    disable_preview(@admin)

    patch portfolio_benchmark_path, params: { benchmark: { ticker: "AAPL|XNAS" } }

    assert_redirected_to root_path
    assert_nil @family.reload.benchmark_security
  end

  # The choice is the family's: another family's benchmark never changes.
  test "writes only the signed-in user's family" do
    other = families(:empty)
    other.benchmarks.create!(security: securities(:msft), primary: true)

    patch portfolio_benchmark_path, params: { benchmark: { ticker: "AAPL|XNAS" } }

    assert_equal securities(:msft), other.reload.benchmark_security
  end

  private
    def enable_preview(user)
      user.update!(preferences: (user.preferences || {}).merge("preview_features_enabled" => true))
    end

    def disable_preview(user)
      user.update!(preferences: (user.preferences || {}).merge("preview_features_enabled" => false))
    end
end
