require "test_helper"

class ProviderMerchant::EnhancerTest < ActiveSupport::TestCase
  include EntriesTestHelper, ActiveJob::TestHelper

  setup do
    @family = families(:dylan_family)
    @account = @family.accounts.create!(name: "Enhancer test", balance: 100, currency: "USD", accountable: Depository.new)
    Setting.stubs(:brand_fetch_client_id).returns("test_client_id")
    Setting.stubs(:brand_fetch_logo_size).returns(40)
    use_ai_routes
  end

  def provider_merchant(name, **attributes)
    ProviderMerchant.create!(source: "lunchflow", name:, provider_merchant_id: "lf_#{name.parameterize}", **attributes).tap do |merchant|
      create_transaction(account: @account, name: "#{name} purchase", merchant:)
    end
  end

  # Answers each request with a website per merchant name in `urls` (nil when not listed).
  def stub_websites(urls)
    stub_ai(:enhance_merchants) do |request|
      ids = request.schema.dig(:properties, :merchants, :items, :properties, :merchant_id, :enum)
      { merchants: ids.map { |id| { merchant_id: id, business_url: urls[ProviderMerchant.find(id).name] } } }
    end
  end

  def enhance = perform_enqueued_jobs { ProviderMerchant::Enhancer.enhance_later(@family) }

  test "enhances provider merchants with their website and a logo" do
    merchant = provider_merchant("Walmart")
    requests = stub_websites("Walmart" => "walmart.com")

    enhance

    assert_equal "walmart.com", merchant.reload.website_url
    assert_equal "https://cdn.brandfetch.io/walmart.com/icon/fallback/lettermark/w/40/h/40?c=test_client_id", merchant.logo_url
    assert_includes requests.first.input, "Walmart"
  end

  test "leaves merchants the model returns null for" do
    merchant = provider_merchant("Local Diner")
    stub_websites({})

    enhance

    assert_nil merchant.reload.website_url
  end

  test "a deadlock while merging duplicates leaves the website unsaved, so the retry still merges them" do
    merchant = provider_merchant("Walmart")
    enhancer = ProviderMerchant::Enhancer.new(@family)
    enhancer.stubs(:deduplicate_by_website).raises(ActiveRecord::Deadlocked)

    assert_raises(ActiveRecord::Deadlocked) do
      enhancer.apply_ai(Ai::Result.new(value: { merchants: [ { merchant_id: merchant.id, business_url: "walmart.com" } ] }))
    end
    assert_nil merchant.reload.website_url
  end

  test "deduplicates merchants by website" do
    lunchflow = provider_merchant("Walmart")
    ai_merchant = ProviderMerchant.create!(source: "ai", name: "Walmart", website_url: "walmart.com",
      logo_url: "https://cdn.brandfetch.io/walmart.com/icon/fallback/lettermark/w/40/h/40?c=test_client_id")
    duplicate = create_transaction(account: @account, name: "Walmart purchase 2", merchant: ai_merchant).transaction
    stub_websites("Walmart" => "walmart.com")

    enhance

    assert_equal "walmart.com", lunchflow.reload.website_url
    assert_equal lunchflow.id, duplicate.reload.merchant_id
  end

  test "a website another run saved first still merges this family's duplicates" do
    lunchflow = provider_merchant("Walmart")
    ai_merchant = ProviderMerchant.create!(source: "ai", name: "Walmart", website_url: "walmart.com")
    duplicate = create_transaction(account: @account, name: "Walmart purchase 2", merchant: ai_merchant).transaction
    enhancer = ProviderMerchant::Enhancer.new(@family)
    enhancer.ai_generation   # this run picks the merchant up while it has no website
    lunchflow.update_columns(website_url: "walmart.com")   # another family's run saves it first

    enhancer.apply_ai(Ai::Result.new(value: { merchants: [ { merchant_id: lunchflow.id, business_url: "walmart.com" } ] }))

    assert_equal lunchflow.id, duplicate.reload.merchant_id
  end

  test "a website cleared between the check and the lock merges nothing" do
    lunchflow = provider_merchant("Walmart", website_url: "walmart.com")
    blank = provider_merchant("Corner Shop")   # no website, like every unenhanced merchant
    corner_purchase = blank.transactions.first
    ProviderMerchant.any_instance.stubs(:with_lock).with { true }.yields
    ProviderMerchant.any_instance.stubs(:website_url).returns(nil)   # another writer cleared it under the lock

    ProviderMerchant::Enhancer.new(@family, window: later_window([ lunchflow.id ])).ai_generation

    assert_equal blank.id, corner_purchase.reload.merchant_id
  end

  test "a run asks about the merchants that lacked a website at the click, a batch at a time" do
    use_ai_model_settings(batch_size: 1)
    walmart = provider_merchant("Walmart")
    target = provider_merchant("Target")
    requests = stub_websites("Walmart" => "walmart.com", "Target" => "target.com")

    ProviderMerchant::Enhancer.enhance_later(@family)
    late = provider_merchant("Costco")   # assigned after the click
    ActiveJob::Base.execute(enqueued_jobs.shift.stringify_keys) until enqueued_jobs.empty?

    assert_equal 2, requests.size
    assert_equal [ "walmart.com", "target.com" ], [ walmart, target ].map { _1.reload.website_url }
    assert_nil late.reload.website_url
    assert_equal 0, Ai::GenerationRun.count
  end

  test "a second run isn't queued while the family's run is unfinished, and is once it ends" do
    stub_websites({})

    assert_enqueued_jobs 1, only: Ai::GenerationJob do
      assert ProviderMerchant::Enhancer.enhance_later(@family)
      assert_not ProviderMerchant::Enhancer.enhance_later(@family)
    end
    perform_enqueued_jobs

    assert ProviderMerchant::Enhancer.enhance_later(@family)
  end

  test "a run waiting for delivery still holds the lease, however long it waits" do
    Ai::GenerationJob.any_instance.stubs(:enqueue).returns(false)

    assert ProviderMerchant::Enhancer.enhance_later(@family)
    travel 2.hours
    assert_not ProviderMerchant::Enhancer.enhance_later(@family)
    assert Ai::GenerationRun.sole.next_job
  end

  test "makes no call when nothing needs a website, and ends the run" do
    provider_merchant("Amazon", website_url: "amazon.com")
    requests = stub_websites({})

    enhance

    assert_empty requests
    assert_equal 0, Ai::GenerationRun.count
  end

  # Logos aren't AI: a merchant that already has a website but no logo (issue #2925) waits for
  # the family sync's backfill, and a click queues only the AI run.
  test "a click queues only the AI run, which never touches a logo" do
    merchant = provider_merchant("Amazon", website_url: "amazon.com")
    merchant.update_column(:logo_url, nil)
    requests = stub_websites({})

    assert_enqueued_jobs(1) { ProviderMerchant::Enhancer.enhance_later(@family) }
    assert_enqueued_with(job: Ai::GenerationJob)
    perform_enqueued_jobs

    assert_empty requests
    assert_nil merchant.reload.logo_url
  end

  test "keeps a provider-supplied logo when adding the website" do
    merchant = provider_merchant("Binance", logo_url: "https://coinstats.app/binance.png")
    stub_websites("Binance" => "binance.com")

    enhance

    assert_equal "binance.com", merchant.reload.website_url
    assert_equal "https://coinstats.app/binance.png", merchant.logo_url
  end

  # Drift bug 3: a failed batch used to be skipped without a word.
  test "a failure is logged and ends the run" do
    provider_merchant("Walmart")
    stub_ai(:enhance_merchants, raises: Ai::Error::Refused.new("bad", status: 400))

    assert_difference -> { DebugLogEntry.where(category: "merchant_enhancement", level: "error").count }, 1 do
      enhance
    end
    assert_equal 0, Ai::GenerationRun.count
  end

  test "a run that can't be saved raises EnqueueError, keeping the cause, and holds nothing" do
    Ai::GenerationRun.stubs(:start!).raises(ActiveRecord::StatementInvalid, "connection lost")

    error = assert_raises(ActiveJob::EnqueueError) { ProviderMerchant::Enhancer.enhance_later(@family) }
    assert_kind_of ActiveRecord::StatementInvalid, error.cause
    assert_equal 0, Ai::GenerationRun.count
  end

  # #5709: without a family admin's AI switch nothing is sent, and the run fails, saying why.
  test "sends nothing while no family admin has turned AI on, and records the failure" do
    @family.users.update_all(ai_enabled: false)
    merchant = provider_merchant("Walmart")
    requests = stub_websites("Walmart" => "walmart.com")

    enhance

    assert_empty requests
    assert_nil merchant.reload.website_url
    assert_equal 0, Ai::GenerationRun.count, "the run ended, so the next click can start one"
    entry = DebugLogEntry.where(category: "merchant_enhancement").order(:created_at).last
    assert_equal "Ai::Error::Unavailable", entry.metadata["error_class"]
    assert_includes entry.metadata["error_message"], "no_family_consent"
  end

  # Most merchants without a website are people from bank transfers. Their names must not go to
  # the AI again on every run when it never finds a website.
  test "does not ask again about a merchant the AI found no website for" do
    merchant = provider_merchant("Jane Doe")
    requests = stub_websites({})

    freeze_time do
      enhance
      assert lookup_for(merchant).not_found?
      assert_equal Time.current, lookup_for(merchant).attempted_at
    end

    assert_not_includes ProviderMerchant::Enhancer.unenhanced(@family), merchant
    enhance
    assert_equal 1, requests.size
  end

  # ProviderMerchants are shared by all families, but the answer came from one family's model. A
  # miss there must not hold the merchant back for the others.
  test "a not_found answer only holds the merchant back for the family that asked" do
    merchant = provider_merchant("Corner Bakery")
    other_family = families(:empty)
    other_account = other_family.accounts.create!(name: "Other", balance: 100, currency: "USD", accountable: Depository.new)
    create_transaction(account: other_account, name: "Corner Bakery", merchant:)
    stub_websites({})

    enhance

    assert_not_includes ProviderMerchant::Enhancer.unenhanced(@family), merchant
    assert_includes ProviderMerchant::Enhancer.unenhanced(other_family), merchant
    assert_nil lookup_for(merchant, other_family)
    assert_nil merchant.reload.website_url
  end

  # Only the family's own merchants may go to its AI, also with lookups stored.
  test "a run holds only the family's own merchants" do
    own = provider_merchant("Own Shop")
    foreign = ProviderMerchant.create!(source: "lunchflow", name: "Foreign Person", provider_merchant_id: "lf_foreign")
    other_account = families(:empty).accounts.create!(name: "Other", balance: 100, currency: "USD", accountable: Depository.new)
    create_transaction(account: other_account, name: "Foreign Person", merchant: foreign)
    MerchantWebsiteLookup.record!(family: @family, merchant_ids: [ own.id ], status: :failed)

    expected = @family.assigned_merchants.where(type: "ProviderMerchant", website_url: [ nil, "" ]).pluck(:id)
    ids = ProviderMerchant::Enhancer.unenhanced(@family).pluck(:id)

    assert_equal expected.sort, ids.sort
    assert_includes ids, own.id
    assert_not_includes ids, foreign.id
  end

  # The same merchant listed twice, once with a website, counts as found.
  test "a merchant answered with a website and with null counts as found" do
    merchant = provider_merchant("Twice Shop")

    ProviderMerchant::Enhancer.new(@family).apply_ai(Ai::Result.new(value: { merchants: [
      { merchant_id: merchant.id, business_url: "twice.com" },
      { merchant_id: merchant.id, business_url: nil }
    ] }))

    assert lookup_for(merchant).found?
  end

  # Weaker models (e.g. local ones behind an OpenAI-compatible endpoint) may answer only part of
  # the batch; a merchant they skipped was never judged.
  test "records found, and keeps a merchant left out of the answer due" do
    answered = provider_merchant("Shop")
    omitted = provider_merchant("Other")

    ProviderMerchant::Enhancer.new(@family).apply_ai(Ai::Result.new(value: { merchants: [
      { merchant_id: answered.id, business_url: "shop.com" }
    ] }))

    assert_equal "shop.com", answered.reload.website_url
    assert lookup_for(answered).found?
    assert lookup_for(omitted).failed?
    assert_includes ProviderMerchant::Enhancer.unenhanced(@family), omitted
    assert_not_includes ProviderMerchant::Enhancer.unenhanced(@family), answered
  end

  # A person never gets a website, so a not_found merchant is not sent again, however long ago it
  # was asked.
  test "never asks again about a not_found merchant" do
    merchant = provider_merchant("John Doe")
    MerchantWebsiteLookup.create!(family: @family, merchant:, status: :not_found, attempted_at: 5.years.ago)
    requests = stub_websites({})

    enhance

    assert_empty requests
  end

  # A failed lookup is retried, and a later answer replaces the status.
  test "asks again about a failed merchant" do
    merchant = provider_merchant("New Cafe")
    MerchantWebsiteLookup.create!(family: @family, merchant:, status: :failed, attempted_at: 1.minute.ago)
    stub_websites("New Cafe" => "newcafe.com")

    enhance

    assert_equal "newcafe.com", merchant.reload.website_url
    assert lookup_for(merchant).found?
    assert_equal 1, MerchantWebsiteLookup.where(family: @family, merchant:).count
  end

  # A failed call (e.g. an expired API key) says nothing about the merchants, so they stay due.
  test "a failed AI call records nothing and keeps merchants due" do
    merchant = provider_merchant("Walmart")
    stub_ai(:enhance_merchants, raises: Ai::Error::Refused.new("bad", status: 400))

    enhance

    assert_nil lookup_for(merchant)
    assert_includes ProviderMerchant::Enhancer.unenhanced(@family), merchant
  end

  # The model listed the merchant twice; the merge must not let the null answer win.
  test "a merchant answered with a website and with null gets the website in either order" do
    [ [ "first.com", nil ], [ nil, "second.com" ] ].each_with_index do |urls, index|
      merchant = provider_merchant("Twice Shop #{index}")
      stub_ai(:enhance_merchants) do |request|
        ids = request.schema.dig(:properties, :merchants, :items, :properties, :merchant_id, :enum)
        { merchants: ids.flat_map { |id| urls.map { |url| { merchant_id: id, business_url: url } } } }
      end

      enhance

      assert_equal urls.compact.first, merchant.reload.website_url
      assert lookup_for(merchant).found?
    end
  end

  # An answer without the website field (possible on a json_object route) is no explicit null.
  test "a merchant answered without a website field stays due" do
    unjudged = provider_merchant("Field Missing Shop")
    answered = provider_merchant("Answered Shop")
    stub_ai(:enhance_merchants) do |request|
      ids = request.schema.dig(:properties, :merchants, :items, :properties, :merchant_id, :enum)
      { merchants: ids.map { |id| id == unjudged.id ? { merchant_id: id } : { merchant_id: id, business_url: nil } } }
    end

    enhance

    assert lookup_for(answered).not_found?
    assert_not lookup_for(unjudged)&.not_found?
    assert_includes ProviderMerchant::Enhancer.unenhanced(@family), unjudged
  end

  private
    def lookup_for(merchant, family = @family)
      MerchantWebsiteLookup.find_by(family:, merchant:)
    end

    # A window after the run's first, its ids left over from the batch before.
    def later_window(ids)
      Ai::GenerationRun.start!(family: @family, feature: :enhance_merchants, ids:).window(cursor: ids.size, pending: ids, size: 25)
    end
end
