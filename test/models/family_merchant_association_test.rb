require "test_helper"

class FamilyMerchantAssociationTest < ActiveSupport::TestCase
  setup do
    @family = families(:dylan_family)
    @a, @b, @c = %w[A B C].map do |letter|
      ProviderMerchant.create!(source: "lunchflow", name: "Shop #{letter}", provider_merchant_id: "lf_shop_#{letter}")
    end
  end

  test "record_merge! moves earlier merges into a duplicate on to the new target" do
    FamilyMerchantAssociation.record_merge!(@family, duplicates: [ @a ], target: @b)
    FamilyMerchantAssociation.record_merge!(@family, duplicates: [ @b ], target: @c)

    assert_equal @c.id, merged_into(@a)
    assert_equal @c.id, merged_into(@b)
  end

  test "record_merge! drops the target's own earlier merge so no cycle forms" do
    FamilyMerchantAssociation.record_merge!(@family, duplicates: [ @a ], target: @b)
    FamilyMerchantAssociation.record_merge!(@family, duplicates: [ @b ], target: @a)

    assert_nil merged_into(@a)
    assert_equal @a.id, merged_into(@b)
  end

  test "record_merge! turns a recent unlink into a merge the cleaner keeps" do
    FamilyMerchantAssociation.create!(family: @family, merchant: @a, unlinked_at: 40.days.ago)

    FamilyMerchantAssociation.record_merge!(@family, duplicates: [ @a ], target: @b)
    DataCleanerJob.perform_now

    association = FamilyMerchantAssociation.find_by!(family: @family, merchant: @a)
    assert_nil association.unlinked_at
    assert_equal @b.id, association.merged_into_id
  end

  test "record_merge! only touches the given family" do
    other = families(:empty)
    FamilyMerchantAssociation.record_merge!(other, duplicates: [ @a ], target: @b)
    FamilyMerchantAssociation.record_merge!(@family, duplicates: [ @b ], target: @c)

    assert_equal @b.id, FamilyMerchantAssociation.find_by!(family: other, merchant: @a).merged_into_id
  end

  private
    def merged_into(merchant)
      FamilyMerchantAssociation.find_by(family: @family, merchant: merchant)&.merged_into_id
    end
end
