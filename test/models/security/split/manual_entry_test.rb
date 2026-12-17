require "test_helper"

class Security::Split::ManualEntryTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @security = securities(:aapl)
  end

  test "records a manual split and rebuilds every holder" do
    entry = Security::Split::ManualEntry.new(ex_date: 3.days.ago.to_date.iso8601, numerator: "2", denominator: "1")

    assert_enqueued_with(job: SecuritySplitRematerializeJob) do
      split = entry.record_for(@security)
      assert split.persisted?
      assert_equal "manual", split.source
      assert_equal Rational(2, 1), split.ratio
    end
  end

  test "a manual entry replaces a provider split on the same ex-date" do
    date = 10.days.ago.to_date
    Security::Split.record!(security: @security, ex_date: date, numerator: 3, denominator: 1, source: "snaptrade")

    split = Security::Split::ManualEntry.new(ex_date: date, numerator: 4, denominator: 1).record_for(@security)

    assert_equal 1, @security.splits.where(ex_date: date).count
    assert split.manual?
    assert_equal Rational(4, 1), split.reload.ratio
  end

  test "refuses an ex-date in the future" do
    entry = Security::Split::ManualEntry.new(ex_date: 1.day.from_now.to_date, numerator: 2, denominator: 1)

    assert_no_difference -> { Security::Split.count } do
      assert_equal false, entry.record_for(@security)
    end
    assert entry.errors.added?(:ex_date, :in_future)
  end

  test "accepts today's ex-date" do
    assert Security::Split::ManualEntry.new(ex_date: Date.current, numerator: 1, denominator: 10).valid?
  end

  test "refuses terms that are not positive whole numbers" do
    [
      [ "2.5", "1" ], [ "abc", "1" ], [ "0", "1" ], [ "-2", "1" ], [ "", "1" ], [ "2", "1,5" ], [ "10001", "1" ], [ "1", "10001" ]
    ].each do |numerator, denominator|
      entry = Security::Split::ManualEntry.new(ex_date: Date.current, numerator: numerator, denominator: denominator)
      assert_not entry.valid?, "#{numerator}:#{denominator} should be refused"
    end
  end

  test "accepts terms up to the cap" do
    assert Security::Split::ManualEntry.new(ex_date: Date.current, numerator: 1, denominator: Security::Split::ManualEntry::MAX_TERM).valid?
  end

  test "refuses a one-to-one ratio" do
    entry = Security::Split::ManualEntry.new(ex_date: Date.current, numerator: 5, denominator: 5)

    assert_not entry.valid?
    assert entry.errors.of_kind?(:denominator, :other_than)
  end

  test "revises a manual split, moving its ex-date" do
    split = Security::Split.record!(security: @security, ex_date: 20.days.ago.to_date, numerator: 2, denominator: 1, source: "manual")

    entry = Security::Split::ManualEntry.new(ex_date: 15.days.ago.to_date, numerator: 1, denominator: 4)
    assert entry.revise(split)

    split.reload
    assert_equal 15.days.ago.to_date, split.ex_date
    assert_equal Rational(1, 4), split.ratio
  end

  test "moving onto a taken ex-date comes back as a form error" do
    taken = 5.days.ago.to_date
    Security::Split.record!(security: @security, ex_date: taken, numerator: 2, denominator: 1, source: "snaptrade")
    split = Security::Split.record!(security: @security, ex_date: 30.days.ago.to_date, numerator: 2, denominator: 1, source: "manual")

    entry = Security::Split::ManualEntry.new(ex_date: taken, numerator: 3, denominator: 1)

    assert_equal false, entry.revise(split)
    assert entry.errors[:ex_date].any?
    assert_equal 30.days.ago.to_date, split.reload.ex_date
  end
end
