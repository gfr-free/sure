require "test_helper"

class ProviderMerchant::EnhancerTest < ActiveSupport::TestCase
  include EntriesTestHelper, ProviderTestHelper, ActiveJob::TestHelper

  setup do
    use_ai_routes
    @family = families(:dylan_family)
    @account = @family.accounts.create!(name: "Enhancer test", balance: 100, currency: "USD", accountable: Depository.new)
    @llm_provider = mock
    Provider::Registry.stubs(:get_provider).with(:openai).returns(@llm_provider)
    Setting.stubs(:brand_fetch_client_id).returns("test_client_id")
    Setting.stubs(:brand_fetch_logo_size).returns(40)
  end

  test "batches holds one LLM call's worth of merchants each" do
    3.times do |i|
      merchant = ProviderMerchant.create!(source: "lunchflow", name: "Shop #{i}", provider_merchant_id: "lf_shop_#{i}")
      create_transaction(account: @account, name: "Shop #{i}", merchant: merchant)
    end
    unenhanced = @family.assigned_merchants.where(type: "ProviderMerchant", website_url: [ nil, "" ]).pluck(:id)

    with_env_overrides("LLM_MAX_ITEMS_PER_CALL" => "2") do
      batches = ProviderMerchant::Enhancer.new(@family).batches

      assert_equal (unenhanced.size / 2.0).ceil, batches.size
      assert batches.all? { |ids| ids.size <= 2 }
      assert_equal unenhanced.sort, batches.flatten.sort
    end
  end

  test "sends nothing while no family admin has turned AI on" do
    @family.users.update_all(ai_enabled: false)
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Shop", provider_merchant_id: "lf_shop")
    create_transaction(account: @account, name: "Shop", merchant: merchant)
    @llm_provider.expects(:enhance_provider_merchants).never

    assert_empty ProviderMerchant::Enhancer.new(@family).batches
    assert_equal 0, ProviderMerchant::Enhancer.new(@family).enhance[:enhanced]
  end

  test "enhance with merchant_ids sends only those merchants" do
    first, second = 2.times.map do |i|
      ProviderMerchant.create!(source: "lunchflow", name: "Shop #{i}", provider_merchant_id: "lf_shop_#{i}").tap do |merchant|
        create_transaction(account: @account, name: "Shop #{i}", merchant: merchant)
      end
    end

    @llm_provider.expects(:enhance_provider_merchants).with do |*_args, **kwargs|
      kwargs[:merchants].map { |m| m[:id] } == [ first.id ]
    end.returns(provider_success_response([])).once

    ProviderMerchant::Enhancer.new(@family, merchant_ids: [ first.id ]).enhance
    assert_nil second.reload.website_url
  end

  test "enhances provider merchants with website and logo" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Walmart", provider_merchant_id: "lf_walmart")
    create_transaction(account: @account, name: "Walmart purchase", merchant: merchant)

    provider_response = provider_success_response([
      EnhancedMerchant.new(merchant_id: merchant.id, business_url: "walmart.com")
    ])

    @llm_provider.expects(:enhance_provider_merchants).returns(provider_response).once

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 1, result[:enhanced]
    assert_equal "walmart.com", merchant.reload.website_url
    assert_equal "https://cdn.brandfetch.io/walmart.com/icon/fallback/lettermark/w/40/h/40?c=test_client_id", merchant.logo_url
  end

  test "skips merchants when LLM returns null" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Local Diner", provider_merchant_id: "lf_local")
    create_transaction(account: @account, name: "Local diner", merchant: merchant)

    provider_response = provider_success_response([
      EnhancedMerchant.new(merchant_id: merchant.id, business_url: nil)
    ])

    @llm_provider.expects(:enhance_provider_merchants).returns(provider_response).once

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 0, result[:enhanced]
    assert_nil merchant.reload.website_url
  end

  test "deduplicates merchants by website_url" do
    lunchflow_merchant = ProviderMerchant.create!(source: "lunchflow", name: "Walmart", provider_merchant_id: "lf_walmart")
    ai_merchant = ProviderMerchant.create!(source: "ai", name: "Walmart", website_url: "walmart.com",
      logo_url: "https://cdn.brandfetch.io/walmart.com/icon/fallback/lettermark/w/40/h/40?c=test_client_id")

    txn1 = create_transaction(account: @account, name: "Walmart purchase 1", merchant: lunchflow_merchant).transaction
    txn2 = create_transaction(account: @account, name: "Walmart purchase 2", merchant: ai_merchant).transaction

    provider_response = provider_success_response([
      EnhancedMerchant.new(merchant_id: lunchflow_merchant.id, business_url: "walmart.com")
    ])

    @llm_provider.expects(:enhance_provider_merchants).returns(provider_response).once

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 1, result[:enhanced]
    assert_equal 1, result[:deduplicated]
    assert_equal "walmart.com", lunchflow_merchant.reload.website_url

    # AI merchant's transactions should be reassigned to the lunchflow merchant
    assert_equal lunchflow_merchant.id, txn2.reload.merchant_id
    assert_equal lunchflow_merchant.id, txn1.reload.merchant_id
  end

  test "returns zero counts when no LLM provider" do
    # No provider configured: preferred_llm_provider checks both before nil.
    Provider::Registry.stubs(:get_provider).with(:openai).returns(nil)
    Provider::Registry.stubs(:get_provider).with(:anthropic).returns(nil)

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 0, result[:enhanced]
    assert_equal 0, result[:deduplicated]
  end

  test "returns zero counts when no unenhanced merchants" do
    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 0, result[:enhanced]
    assert_equal 0, result[:deduplicated]
  end

  test "skips merchants that already have website_url" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Amazon", provider_merchant_id: "lf_amazon", website_url: "amazon.com")
    create_transaction(account: @account, name: "Amazon order", merchant: merchant)

    # Should not call LLM because no merchants need enhancement
    @llm_provider.expects(:enhance_provider_merchants).never

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 0, result[:enhanced]
  end

  # Issue #2925: a website that arrived before Brandfetch was configured left the
  # merchant without a logo, and the enhancer never selected it again.
  test "backfills logos for merchants that already have a website without calling the LLM" do
    merchant = ProviderMerchant.create!(source: "akahu", name: "Amazon", provider_merchant_id: "ak_amazon", website_url: "amazon.com")
    merchant.update_column(:logo_url, nil)
    create_transaction(account: @account, name: "Amazon order", merchant: merchant)

    @llm_provider.expects(:enhance_provider_merchants).never

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 1, result[:logos]
    assert_equal "https://cdn.brandfetch.io/amazon.com/icon/fallback/lettermark/w/40/h/40?c=test_client_id", merchant.reload.logo_url
  end

  test "backfills logos without an LLM provider" do
    Provider::Registry.stubs(:get_provider).with(:openai).returns(nil)
    Provider::Registry.stubs(:get_provider).with(:anthropic).returns(nil)
    merchant = ProviderMerchant.create!(source: "ai", name: "Amazon", website_url: "amazon.com")
    merchant.update_column(:logo_url, nil)
    create_transaction(account: @account, name: "Amazon order", merchant: merchant)

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 1, result[:logos]
    assert merchant.reload.logo_url.present?
  end

  # A logo backfill failure is cosmetic and must not abort the enhance run —
  # otherwise it would skip LLM enhancement and deduplication for the family.
  test "a logo backfill failure does not prevent enhancement" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Walmart", provider_merchant_id: "lf_walmart")
    create_transaction(account: @account, name: "Walmart purchase", merchant: merchant)
    ProviderMerchant.stubs(:backfill_logos).raises(StandardError, "boom")

    provider_response = provider_success_response([
      EnhancedMerchant.new(merchant_id: merchant.id, business_url: "walmart.com")
    ])
    @llm_provider.expects(:enhance_provider_merchants).returns(provider_response).once

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 0, result[:logos]
    assert_equal 1, result[:enhanced]
    assert_equal "walmart.com", merchant.reload.website_url
  end

  test "keeps a provider-supplied logo when adding the website" do
    merchant = ProviderMerchant.create!(source: "coinstats", name: "Binance", provider_merchant_id: "cs_binance", logo_url: "https://coinstats.app/binance.png")
    create_transaction(account: @account, name: "Binance transfer", merchant: merchant)

    provider_response = provider_success_response([
      EnhancedMerchant.new(merchant_id: merchant.id, business_url: "binance.com")
    ])
    @llm_provider.expects(:enhance_provider_merchants).returns(provider_response).once

    result = ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal 1, result[:enhanced]
    assert_equal "binance.com", merchant.reload.website_url
    assert_equal "https://coinstats.app/binance.png", merchant.logo_url
  end

  # Most merchants without a website are people from bank transfers. Their names
  # must not go to the LLM again on every run when it never finds a website.
  test "does not ask again about a merchant the LLM found no website for" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Jane Doe", provider_merchant_id: "lf_jane")
    create_transaction(account: @account, name: "Transfer from Jane Doe", merchant: merchant)

    @llm_provider.expects(:enhance_provider_merchants)
      .returns(provider_success_response([ EnhancedMerchant.new(merchant_id: merchant.id, business_url: nil) ])).once

    freeze_time do
      ProviderMerchant::Enhancer.new(@family).enhance
      assert lookup_for(merchant).not_found?
      assert_equal Time.current, lookup_for(merchant).attempted_at
    end

    assert_empty ProviderMerchant::Enhancer.new(@family).batches
    ProviderMerchant::Enhancer.new(@family).enhance # the expectation above allows only one call
  end

  # ProviderMerchants are shared by all families, but the answer came from one
  # family's model. A miss there must not hold the merchant back for the others.
  test "a not_found answer only holds the merchant back for the family that asked" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Corner Bakery", provider_merchant_id: "lf_bakery")
    create_transaction(account: @account, name: "Corner Bakery", merchant: merchant)
    other_family = families(:empty)
    other_account = other_family.accounts.create!(name: "Other", balance: 100, currency: "USD", accountable: Depository.new)
    create_transaction(account: other_account, name: "Corner Bakery", merchant: merchant)

    @llm_provider.expects(:enhance_provider_merchants)
      .returns(provider_success_response([ EnhancedMerchant.new(merchant_id: merchant.id, business_url: nil) ])).once

    ProviderMerchant::Enhancer.new(@family).enhance

    assert_not_includes ProviderMerchant::Enhancer.new(@family).batches.flatten, merchant.id
    assert_includes ProviderMerchant::Enhancer.new(other_family).batches.flatten, merchant.id
    assert_nil lookup_for(merchant, other_family)
    assert_nil merchant.reload.website_url
  end

  # Only the family's own merchants may go to its LLM, also with lookups stored.
  test "batches hold only the family's own merchants" do
    own = ProviderMerchant.create!(source: "lunchflow", name: "Own Shop", provider_merchant_id: "lf_own")
    create_transaction(account: @account, name: "Own Shop", merchant: own)
    foreign = ProviderMerchant.create!(source: "lunchflow", name: "Foreign Person", provider_merchant_id: "lf_foreign")
    other_account = families(:empty).accounts.create!(name: "Other", balance: 100, currency: "USD", accountable: Depository.new)
    create_transaction(account: other_account, name: "Foreign Person", merchant: foreign)
    MerchantWebsiteLookup.record!(family: @family, merchant_ids: [ own.id ], status: :failed)

    expected = @family.assigned_merchants.where(type: "ProviderMerchant", website_url: [ nil, "" ]).pluck(:id)
    batches = ProviderMerchant::Enhancer.new(@family).batches.flatten

    assert_equal expected.sort, batches.sort
    assert_includes batches, own.id
    assert_not_includes batches, foreign.id
  end

  # The same merchant listed twice, once with a website, counts as found.
  test "a merchant answered with a website and with null counts as found" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Twice Shop", provider_merchant_id: "lf_twice")
    create_transaction(account: @account, name: "Twice Shop", merchant: merchant)

    @llm_provider.expects(:enhance_provider_merchants).returns(provider_success_response([
      EnhancedMerchant.new(merchant_id: merchant.id, business_url: "twice.com"),
      EnhancedMerchant.new(merchant_id: merchant.id, business_url: nil)
    ])).once

    ProviderMerchant::Enhancer.new(@family).enhance

    assert lookup_for(merchant).found?
  end

  # Weaker models (e.g. local ones behind an OpenAI-compatible endpoint) may
  # answer only part of the batch; a merchant they skipped was never judged.
  test "records found, and keeps a merchant left out of the answer due" do
    answered, omitted = %w[Shop Other].map do |name|
      ProviderMerchant.create!(source: "lunchflow", name: name, provider_merchant_id: "lf_#{name}").tap do |merchant|
        create_transaction(account: @account, name: name, merchant: merchant)
      end
    end

    @llm_provider.expects(:enhance_provider_merchants)
      .returns(provider_success_response([ EnhancedMerchant.new(merchant_id: answered.id, business_url: "shop.com") ])).once

    ProviderMerchant::Enhancer.new(@family).enhance

    assert_equal "shop.com", answered.reload.website_url
    assert lookup_for(answered).found?
    assert lookup_for(omitted).failed?
    assert_includes ProviderMerchant::Enhancer.new(@family).batches.flatten, omitted.id
    assert_not_includes ProviderMerchant::Enhancer.new(@family).batches.flatten, answered.id
  end

  # A person never gets a website, so a not_found merchant is not sent again,
  # however long ago it was asked.
  test "never asks again about a not_found merchant" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "John Doe", provider_merchant_id: "lf_john")
    create_transaction(account: @account, name: "Transfer from John Doe", merchant: merchant)
    MerchantWebsiteLookup.create!(family: @family, merchant: merchant, status: :not_found, attempted_at: 5.years.ago)

    @llm_provider.expects(:enhance_provider_merchants).never

    assert_empty ProviderMerchant::Enhancer.new(@family).batches
    assert_equal 0, ProviderMerchant::Enhancer.new(@family).enhance[:enhanced]
  end

  # A failed lookup is retried, and a later answer replaces the status.
  test "asks again about a failed merchant" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "New Cafe", provider_merchant_id: "lf_cafe")
    create_transaction(account: @account, name: "New Cafe", merchant: merchant)
    MerchantWebsiteLookup.create!(family: @family, merchant: merchant, status: :failed, attempted_at: 1.minute.ago)

    @llm_provider.expects(:enhance_provider_merchants)
      .returns(provider_success_response([ EnhancedMerchant.new(merchant_id: merchant.id, business_url: "newcafe.com") ])).once

    assert_equal 1, ProviderMerchant::Enhancer.new(@family).enhance[:enhanced]
    assert_equal "newcafe.com", merchant.reload.website_url
    assert lookup_for(merchant).found?
    assert_equal 1, MerchantWebsiteLookup.where(family: @family, merchant: merchant).count
  end

  # A failed call (e.g. an expired API key) says nothing about the merchants,
  # so they are recorded as failed but stay due.
  test "a failed LLM call records failed and keeps merchants due" do
    merchant = ProviderMerchant.create!(source: "lunchflow", name: "Walmart", provider_merchant_id: "lf_walmart")
    create_transaction(account: @account, name: "Walmart purchase", merchant: merchant)

    @llm_provider.expects(:enhance_provider_merchants).returns(provider_error_response(StandardError.new("expired key"))).once

    ProviderMerchant::Enhancer.new(@family).enhance

    assert lookup_for(merchant).failed?
    assert_includes ProviderMerchant::Enhancer.new(@family).batches.flatten, merchant.id
  end

  private
    EnhancedMerchant = Provider::LlmConcept::EnhancedMerchant

    def lookup_for(merchant, family = @family)
      MerchantWebsiteLookup.find_by(family: family, merchant: merchant)
    end
end
