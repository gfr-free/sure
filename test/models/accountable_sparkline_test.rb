require "test_helper"

class AccountableSparklineTest < ActiveSupport::TestCase
  setup do
    @user = users(:family_admin)
    Current.session = @user.sessions.create!
  end

  teardown { Current.session = nil }

  test "a group's version stays the same when an account in another group changes" do
    before = version(Depository)

    accounts(:credit_card).update!(balance: 4321)
    @user.family.touch(:latest_sync_completed_at)

    assert_equal before, version(Depository)
  end

  test "a group's version changes when one of its accounts' balances change" do
    before = version(Depository)

    accounts(:depository).balances.first.touch

    assert_not_equal before, version(Depository)
  end

  test "a group's version changes when a rate converting one of its accounts changes" do
    accounts(:depository).update_columns(currency: "EUR")
    ExchangeRate.create!(from_currency: "EUR", to_currency: @user.family.currency, rate: 1.1, date: 2.days.ago.to_date)
    before = version(Depository)

    ExchangeRate.create!(from_currency: "EUR", to_currency: @user.family.currency, rate: 1.2, date: Date.current)

    assert_not_equal before, version(Depository)
  end

  test "the batched version matches the one the sparkline itself serves" do
    assert_equal AccountableSparkline.new(Depository).version, version(Depository)
  end

  private
    def version(accountable)
      AccountableSparkline.versions([ accountable ])[accountable]
    end
end
