class ProviderMerchant::Enhancer
  def initialize(family, merchant_ids: nil)
    @family = family
    @merchant_ids = merchant_ids
  end

  # The unenhanced merchant ids, one batch per LLM call.
  def batches
    return [] unless llm_provider

    unenhanced_merchants.map(&:id).each_slice(Provider::LlmConcept.max_items_per_call).to_a
  end

  def enhance
    # Runs before the LLM checks: generating a logo from a known website needs no
    # LLM, and merchants that already have a website are never sent to it (issue #2925).
    logos = @family.backfill_provider_merchant_logos

    return { enhanced: 0, deduplicated: 0, logos: logos } unless llm_provider
    return { enhanced: 0, deduplicated: 0, logos: logos } if unenhanced_merchants.none?

    Rails.logger.info("Enhancing #{unenhanced_merchants.count} provider merchants for family #{@family.id}")

    enhanced_count = 0
    deduplicated_count = 0

    unenhanced_merchants.each_slice(Provider::LlmConcept.max_items_per_call) do |batch|
      result = llm_provider.enhance_provider_merchants(
        merchants: batch.map { |m| { id: m.id, name: m.name } },
        family: @family
      )

      batch_ids = batch.map(&:id)

      unless result.success?
        # Without this the run looked successful ("Enhanced 0 merchants") while
        # every call failed, e.g. on an expired API key. Only the class: some
        # messages quote the LLM's answer, which can contain merchant names. The
        # full error is on the failed llm_usages row (Settings > LLM usage).
        Rails.logger.warn("Merchant enhancement call failed for family #{@family.id}: #{result.error.class}")
        record_lookup(batch_ids, :failed)
        next
      end

      # Only an explicit null answer means the LLM knows no website for the name.
      not_found_ids = result.data.select { |e| e.business_url.blank? }.map(&:merchant_id) & batch_ids

      result.data.each do |enhancement|
        next unless enhancement.business_url.present?

        merchant = batch.find { |m| m.id == enhancement.merchant_id }
        next unless merchant
        next if merchant.website_url.present? # Skip if already enhanced (race condition guard)

        # Step 1: Update the provider merchant's website. ProviderMerchant generates
        # the Brandfetch logo itself, keeping a logo the provider already supplied.
        merchant.update!(website_url: enhancement.business_url, website_lookup_status: :found, website_lookup_attempted_at: Time.current)
        enhanced_count += 1

        # Step 2: Deduplicate — find other merchants with the same website_url
        # and merge them INTO this provider merchant (prefer provider over AI)
        deduplicated_count += deduplicate_by_website(merchant, enhancement.business_url)
      rescue ActiveRecord::RecordInvalid => e
        Rails.logger.error("Failed to enhance merchant #{merchant.id}: #{e.message}")
      end

      record_lookup(not_found_ids, :not_found)
      # Left out of the answer, or the website could not be saved.
      record_lookup(batch_ids - not_found_ids, :failed)
    end

    Rails.logger.info("Enhanced #{enhanced_count} merchants, deduplicated #{deduplicated_count} for family #{@family.id}")

    { enhanced: enhanced_count, deduplicated: deduplicated_count, logos: logos }
  end

  private

    # Stores the lookup outcome on merchants that still have no website, so a
    # merchant that got one in the meantime keeps its found status. ProviderMerchants
    # are shared across families, which is intended: the answer for a name does
    # not depend on the family. update_all leaves updated_at alone on purpose.
    def record_lookup(merchant_ids, status)
      return if merchant_ids.empty?

      ProviderMerchant.where(id: merchant_ids, website_url: [ nil, "" ])
                      .update_all(website_lookup_status: ProviderMerchant.website_lookup_statuses.fetch(status.to_s), website_lookup_attempted_at: Time.current)
    end

    def deduplicate_by_website(target_merchant, website_url)
      # Find duplicate provider merchants assigned to this family with the same website_url.
      # Excludes FamilyMerchants — user-curated merchants should never be touched by dedup.
      duplicates = @family.assigned_merchants
                          .where(type: "ProviderMerchant")
                          .where(website_url: website_url)
                          .where.not(id: target_merchant.id)

      return 0 if duplicates.none?

      count = 0
      duplicates.each do |duplicate|
        # Reassign family's transactions from duplicate to target
        @family.transactions.where(merchant_id: duplicate.id)
               .update_all(merchant_id: target_merchant.id)
        count += 1
      end
      count
    end

    # Honors Setting.llm_provider (issue #2113) — Provider::Anthropic implements
    # enhance_provider_merchants (PR #1984), so merchant enhancement routes to the
    # configured provider, with fallback handled by
    # Provider::Registry.preferred_llm_provider. Nil while the router says the
    # family may not enhance merchants, its consent included.
    def llm_provider
      return @llm_provider if defined?(@llm_provider)

      @llm_provider = (Provider::Registry.preferred_llm_provider if Ai.available?(:enhance_merchants, family: @family))
    end

    def unenhanced_merchants
      @unenhanced_merchants ||= begin
        scope = @family.assigned_merchants.where(type: "ProviderMerchant").merge(ProviderMerchant.website_lookup_due)
        scope = scope.where(id: @merchant_ids) if @merchant_ids
        scope.to_a
      end
    end
end
