require "test_helper"

# Every OpenAI operation records a failed llm_usages row when its call fails, as
# the Anthropic ones already did, so an expired key or exhausted quota shows up
# on Settings > LLM usage instead of failing silently.
class Provider::Openai::FailureRecordingTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @client = mock
    @responses = mock
    @client.stubs(:responses).returns(@responses)
  end

  test "merchant enhancement records an expired key with its error code" do
    @responses.expects(:create).raises(expired_key_error)
    enhancer = Provider::Openai::ProviderMerchantEnhancer.new(
      @client, model: "gpt-4.1", merchants: [ { id: "m1", name: "Apple Services" } ], family: @family
    )

    usage = assert_records_failure { enhancer.enhance_merchants }

    assert_equal "enhance_provider_merchants", usage.operation
    assert_equal "gpt-4.1", usage.model
    assert_equal 401, usage.http_status_code
    assert_equal 1, usage.metadata["merchant_count"]
    assert_includes usage.error_message, "expired_secret_key"
  end

  test "merchant enhancement on a custom provider records the failure" do
    @client.expects(:chat).raises(Faraday::TimeoutError.new("timeout"))
    enhancer = Provider::Openai::ProviderMerchantEnhancer.new(
      @client, model: "llama3", merchants: [ { id: "m1", name: "Shop" } ], custom_provider: true, family: @family, json_mode: "none"
    )

    usage = assert_records_failure { enhancer.enhance_merchants }

    assert_equal "llama3", usage.model
    assert_equal "timeout", usage.error_message
  end

  test "auto categorization records the failure" do
    @responses.expects(:create).raises(expired_key_error)
    categorizer = Provider::Openai::AutoCategorizer.new(
      @client, model: "gpt-4.1", family: @family,
      transactions: [ { id: "1", name: "McDonalds", amount: 20, classification: "expense" } ],
      user_categories: [ { id: "c1", name: "Food", is_subcategory: false, parent_id: nil, classification: "expense" } ]
    )

    usage = assert_records_failure { categorizer.auto_categorize }

    assert_equal "auto_categorize", usage.operation
    assert_equal 1, usage.metadata["transaction_count"]
  end

  test "merchant detection records the failure" do
    @responses.expects(:create).raises(expired_key_error)
    detector = Provider::Openai::AutoMerchantDetector.new(
      @client, model: "gpt-4.1", family: @family,
      transactions: [ { id: "1", name: "McDonalds", amount: 20, classification: "expense" } ],
      user_merchants: []
    )

    usage = assert_records_failure { detector.auto_detect_merchants }

    assert_equal "auto_detect_merchants", usage.operation
  end

  test "PDF processing records the failure" do
    @client.expects(:chat).raises(expired_key_error)
    processor = Provider::Openai::PdfProcessor.new(
      @client, model: "gpt-4.1", pdf_content: "%PDF-1.4 fake".b, max_response_tokens: 512, processing_mode: :text, family: @family
    )
    processor.stubs(:extract_text_from_pdf).returns("Statement text")

    usage = assert_records_failure { processor.process }

    assert_equal "process_pdf", usage.operation
    assert_equal "%PDF-1.4 fake".bytesize, usage.metadata["pdf_size"]
  end

  test "bill setup suggestion records the failure after its retry" do
    @client.expects(:chat).twice.raises(Faraday::BadRequestError.new("400")).then.raises(expired_key_error)
    suggester = Provider::Openai::BillSetupSuggester.new(@client, model: "gpt-4.1", charges: [ { name: "Rent" } ], family: @family)

    usage = assert_records_failure { suggester.suggest }

    assert_equal "suggest_bill_setup", usage.operation
    assert_includes usage.error_message, "expired_secret_key"
  end

  # The json_object rejection is part of normal operation on some hosts; only a
  # call that ends in an error counts as failed.
  test "bill setup suggestion records no failure when its retry succeeds" do
    @client.expects(:chat).twice.raises(Faraday::BadRequestError.new("400")).then
      .returns({ "choices" => [ { "message" => { "content" => "{}" } } ] })
    suggester = Provider::Openai::BillSetupSuggester.new(@client, model: "gpt-4.1", charges: [ { name: "Rent" } ], family: @family)

    assert_no_difference -> { @family.llm_usages.where(status: "failed").count } do
      suggester.suggest
    end
  end

  # An error message can quote the LLM's answer; only the allowlisted code is added.
  test "the error code is added without the rest of the response body" do
    error = Faraday::BadRequestError.new("the server responded with status 400", {
      status: 400,
      body: { "error" => { "code" => "context_length_exceeded", "message" => "Apple Services, Jane Doe ..." } }.to_json
    })
    @responses.expects(:create).raises(error)
    enhancer = Provider::Openai::ProviderMerchantEnhancer.new(@client, model: "gpt-4.1", merchants: [ { id: "m1", name: "Jane Doe" } ], family: @family)

    usage = assert_records_failure { enhancer.enhance_merchants }

    assert_equal "the server responded with status 400 (context_length_exceeded)", usage.error_message
  end

  test "a non-JSON error body leaves the message as it is" do
    error = Faraday::ServerError.new("the server responded with status 502", { status: 502, body: "<html>Bad Gateway</html>" })
    @responses.expects(:create).raises(error)
    enhancer = Provider::Openai::ProviderMerchantEnhancer.new(@client, model: "gpt-4.1", merchants: [ { id: "m1", name: "Shop" } ], family: @family)

    usage = assert_records_failure { enhancer.enhance_merchants }

    assert_equal "the server responded with status 502", usage.error_message
    assert_equal 502, usage.http_status_code
  end

  test "records nothing without a family" do
    @responses.expects(:create).raises(expired_key_error)
    enhancer = Provider::Openai::ProviderMerchantEnhancer.new(@client, model: "gpt-4.1", merchants: [ { id: "m1", name: "Shop" } ])

    assert_no_difference -> { LlmUsage.count } do
      assert_raises(Faraday::UnauthorizedError) { enhancer.enhance_merchants }
    end
  end

  private
    # The error ruby-openai raised on production: the body is a JSON string.
    def expired_key_error
      Faraday::UnauthorizedError.new("the server responded with status 401 for POST https://api.openai.com/v1/responses", {
        status: 401,
        body: { "error" => { "message" => "Your API key has expired.", "type" => "invalid_request_error", "code" => "expired_secret_key" } }.to_json
      })
    end

    def assert_records_failure(&block)
      assert_difference -> { @family.llm_usages.where(status: "failed").count }, 1 do
        assert_raises(StandardError, &block)
      end
      @family.llm_usages.order(:created_at).last
    end
end
