# frozen_string_literal: true

require "test_helper"

class Api::V1::SplitsControllerTest < ActionDispatch::IntegrationTest
  include EntriesTestHelper

  setup do
    @user = users(:family_admin)
    @family = @user.family
    @account = @family.accounts.first
    @entry = create_transaction(account: @account, amount: 100, name: "Splittable")
    @transaction = @entry.entryable

    @user.api_keys.active.destroy_all

    @api_key = ApiKey.create!(
      user: @user,
      name: "Test Read-Write Key",
      scopes: [ "read_write" ],
      display_key: "test_rw_#{SecureRandom.hex(8)}"
    )

    @read_only_api_key = ApiKey.create!(
      user: @user,
      name: "Test Read-Only Key",
      scopes: [ "read" ],
      display_key: "test_ro_#{SecureRandom.hex(8)}",
      source: "mobile"
    )

    Redis.new.del("api_rate_limit:#{@api_key.id}")
    Redis.new.del("api_rate_limit:#{@read_only_api_key.id}")
  end

  def halves
    { split: { splits: [
      { name: "First half",  amount: (@entry.amount / 2).to_s },
      { name: "Second half", amount: (@entry.amount / 2).to_s }
    ] } }
  end

  # CREATE

  test "splits a transaction into children that sum to it" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    assert_response :created

    body = JSON.parse(response.body)
    assert_equal @transaction.id, body["transaction_id"]
    assert_equal 2, body["children"].length

    @entry.reload
    assert @entry.split_parent?
    assert @entry.excluded?, "parent is excluded once split"
    assert_equal @entry.amount, @entry.child_entries.sum(:amount)
  end

  test "assigns categories to children" do
    category = @family.categories.first
    params = { split: { splits: [
      { name: "Categorised", amount: (@entry.amount / 2).to_s, category_id: category.id },
      { name: "Plain",       amount: (@entry.amount / 2).to_s }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created

    categories = @entry.reload.child_entries.map { |c| c.entryable.category_id }
    assert_includes categories, category.id
    assert_includes categories, nil
  end

  test "names a child sent without a name like the split editor when names are generated" do
    @family.update!(auto_generate_transaction_names: true)
    category = categories(:food_and_drink)
    params = { split: { splits: [
      { amount: "60", category_id: category.id, merchant_id: merchants(:amazon).id },
      { name: "", amount: "40" }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created

    assert_equal [ "Food & Drink - Amazon", "Splittable" ], @entry.reload.child_entries.in_split_order.pluck(:name)
  end

  test "defaults a child's name to the parent's when names are not generated" do
    params = { split: { splits: [ { amount: "60", category_id: categories(:food_and_drink).id }, { name: "B", amount: "40" } ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created

    assert_equal [ "Splittable", "B" ], @entry.reload.child_entries.in_split_order.pluck(:name)
  end

  test "keeps the parent's merchant for an omitted merchant_id and none for a null one" do
    @family.update!(auto_generate_transaction_names: true)
    @transaction.update!(merchant: merchants(:netflix))
    params = { split: { splits: [
      { amount: "60" },
      { amount: "40", merchant_id: nil }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created

    children = @entry.reload.child_entries.in_split_order
    assert_equal [ merchants(:netflix).id, nil ], children.map { |child| child.entryable.merchant_id }
    assert_equal [ "Netflix", "Splittable" ], children.map(&:name)
  end

  test "update keeps the parent's merchant for an omitted merchant_id and none for a null one" do
    @transaction.update!(merchant: merchants(:netflix))
    @entry.split!([ { name: "A", amount: 50 }, { name: "B", amount: 50 } ])
    params = { split: { splits: [
      { name: "A", amount: "60" },
      { name: "B", amount: "40", merchant_id: nil }
    ] } }

    patch api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :ok

    children = @entry.reload.child_entries.in_split_order
    assert_equal [ merchants(:netflix).id, nil ], children.map { |child| child.entryable.merchant_id }
  end

  test "returns 422 when the children do not sum to the parent" do
    params = { split: { splits: [ { name: "Too small", amount: "1.00" } ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
    assert_equal "validation_failed", JSON.parse(response.body)["error"]
    assert_not @entry.reload.split_parent?
  end

  test "returns 422 when splits is empty" do
    post api_v1_transaction_split_url(@transaction), params: { split: { splits: [] } },
         headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
  end

  test "returns 422 when an amount is not a finite number" do
    [ "not-a-number", "abc", "12abc", "12\u0000abc", "Infinity", "-Infinity", "NaN", "", nil ].each do |amount|
      params = { split: { splits: [ { name: "Bad", amount: amount }, { name: "Rest", amount: @entry.amount.to_s } ] } }

      post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
      assert_response :unprocessable_entity, amount.inspect
      assert_equal "each split requires a numeric amount", JSON.parse(response.body)["message"], amount.inspect
      assert_not @entry.reload.split_parent?
    end
  end

  test "returns 422 when the transaction is already split" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    assert_response :created

    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
  end

  # SHOW

  test "shows the children of a split transaction" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json

    get api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)
    assert_response :success
    assert_equal 2, JSON.parse(response.body)["children"].length
  end

  test "lists children created at the same instant in a stable order" do
    splits = 3.times.map { |i| { name: "Part #{i}", amount: (@entry.amount / 4).to_s } }
    splits << { name: "Part 3", amount: (@entry.amount - (@entry.amount / 4) * 3).to_s }
    post api_v1_transaction_split_url(@transaction), params: { split: { splits: splits } },
         headers: api_headers(@api_key), as: :json
    assert_response :created

    children = @entry.reload.child_entries
    children.update_all(created_at: Time.zone.parse("2026-05-05 12:00:00"))
    # Rewrite the lowest-id row last so its tuple sits behind the others; without
    # an id tiebreaker PostgreSQL then returns it in the wrong place.
    children.order(:id).first.update_columns(created_at: Time.zone.parse("2026-05-05 12:00:00"), notes: "moved")

    queries = []
    counter = ->(*, payload) { queries << payload[:sql] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      get api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)
    end
    assert_response :success

    row_reads = queries.select { |sql| sql.include?('"entries"."parent_entry_id" =') && sql.include?("ORDER BY") }
    assert row_reads.any?, "expected the split rows to be read"
    assert row_reads.all? { |sql| sql.include?('ORDER BY "entries"."created_at" ASC, "entries"."id" ASC') }, row_reads.join("\n")

    expected = Transaction.where(id: children.select(:entryable_id)).joins(:entry).order("entries.id").pluck(:id)
    assert_equal expected, JSON.parse(response.body)["children"].map { |child| child["id"] }
  end

  test "returns 404 showing a transaction that is not split" do
    get api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)
    assert_response :not_found
  end

  test "resolves a child id to its parent" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    child = @entry.reload.child_entries.first

    get api_v1_transaction_split_url(child.entryable), headers: api_headers(@api_key)
    assert_response :success
    assert_equal @transaction.id, JSON.parse(response.body)["transaction_id"]
  end

  # UPDATE

  test "replaces the children" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json

    thirds = { split: { splits: 3.times.map { |i| { name: "Part #{i}", amount: (@entry.amount / 3).round(2).to_s } } } }
    thirds[:split][:splits][0][:amount] = (@entry.amount - (@entry.amount / 3).round(2) * 2).to_s

    patch api_v1_transaction_split_url(@transaction), params: thirds, headers: api_headers(@api_key), as: :json
    assert_response :success
    assert_equal 3, @entry.reload.child_entries.count
    assert_equal @entry.amount, @entry.child_entries.sum(:amount)
  end

  test "rules keep the names and categories the person gave split parts" do
    category = categories(:food_and_drink)
    body = ->(chosen, open) do
      { split: { splits: [
        { name: "Categorised", amount: chosen.to_s, category_id: category.id },
        { name: "Plain", amount: open.to_s }
      ] } }
    end

    post api_v1_transaction_split_url(@transaction), params: body.call(70, 30), headers: api_headers(@api_key), as: :json
    assert_response :created
    assert_split_parts_survive_rules(@entry, expected_categories: [ category, categories(:income) ], expected_names: %w[Categorised Plain])

    patch api_v1_transaction_split_url(@transaction), params: body.call(60, 40), headers: api_headers(@api_key), as: :json
    assert_response :success
    assert_split_parts_survive_rules(@entry, expected_categories: [ category, categories(:income) ], expected_names: %w[Categorised Plain])
  end

  test "a split part ends up like the same input in POST /transactions" do
    create_split_contract_rule(@family)
    merchant = @family.merchants.create!(name: "Contract merchant", type: "FamilyMerchant")
    row = { category_id: categories(:food_and_drink).id, merchant_id: merchant.id, tag_ids: [ tags(:one).id ] }

    post api_v1_transactions_url, params: { transaction: {
      account_id: @account.id, name: "Contract row", date: @entry.date, currency: @entry.currency,
      amount: 70, nature: "expense", **row
    } }, headers: api_headers(@api_key)
    assert_response :created
    created = Entry.find_by!(entryable_id: JSON.parse(response.body)["id"])

    post api_v1_transaction_split_url(@transaction), params: { split: { splits: [
      { name: "Contract row", amount: "70", **row },
      { name: "Rest", amount: "30" }
    ] } }, headers: api_headers(@api_key), as: :json
    assert_response :created
    part = @entry.child_entries.find_by!(name: "Contract row")

    assert_finished_like created, part
    assert_not part.user_modified?, "the API leaves user_modified to the request, for creates and splits alike"
  end

  test "returns 404 updating a transaction that is not split" do
    patch api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    assert_response :not_found
  end

  test "update refuses while a part is linked as a transfer" do
    part = @entry.split!([ { name: "Principal", amount: 60 }, { name: "Interest", amount: 40 } ]).first
    link_split_part_to_loan(part)

    patch api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json

    assert_response :unprocessable_entity
    assert_equal "validation_failed", JSON.parse(response.body)["error"]
    assert_equal %w[Interest Principal], @entry.reload.child_entries.order(:name).pluck(:name)
  end

  # DESTROY

  test "destroy refuses while a part is linked as a transfer" do
    part = @entry.split!([ { name: "Principal", amount: 60 }, { name: "Interest", amount: 40 } ]).first
    link_split_part_to_loan(part)

    delete api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)

    assert_response :unprocessable_entity
    assert @entry.reload.split_parent?
  end

  test "unsplits a transaction" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json

    delete api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)
    assert_response :no_content

    @entry.reload
    assert_not @entry.split_parent?
    assert_not @entry.excluded?, "parent is restored when unsplit"
  end

  test "returns 404 unsplitting a transaction that is not split" do
    delete api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)
    assert_response :not_found
  end

  # AUTH

  test "read-only key cannot split" do
    post api_v1_transaction_split_url(@transaction), params: halves,
         headers: api_headers(@read_only_api_key), as: :json
    assert_response :forbidden
  end

  test "read-only key cannot unsplit" do
    delete api_v1_transaction_split_url(@transaction), headers: api_headers(@read_only_api_key)
    assert_response :forbidden
  end

  test "read-only key can read a split" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json

    get api_v1_transaction_split_url(@transaction), headers: api_headers(@read_only_api_key)
    assert_response :success
  end

  # Review findings from PR #4117

  test "a read-only share cannot split, even with a read_write key" do
    other = User.create!(family: @family, email: "viewer-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", password_confirmation: "password123", role: "member")
    @account.update!(owner: @user)
    AccountShare.create!(account: @account, user: other, permission: "read_only")
    other.api_keys.active.destroy_all
    key = ApiKey.create!(user: other, name: "Viewer RW", scopes: [ "read_write" ],
                         display_key: "test_v_#{SecureRandom.hex(8)}")
    Redis.new.del("api_rate_limit:#{key.id}")

    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(key), as: :json
    assert_response :forbidden
    assert_equal "You do not have write access to this account", JSON.parse(response.body)["message"]
    assert_not @entry.reload.split_parent?
  end

  test "rejects a category belonging to another family" do
    other_family = Family.create!(name: "Other", currency: "USD", locale: "en", date_format: "%m-%d-%Y")
    foreign = other_family.categories.create!(name: "Foreign", color: "#000000", lucide_icon: "circle")
    params = { split: { splits: [
      { name: "A", amount: (@entry.amount / 2).to_s, category_id: foreign.id },
      { name: "B", amount: (@entry.amount / 2).to_s }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
    assert_not @entry.reload.split_parent?
  end

  test "rounds amounts to the stored scale so children sum exactly" do
    params = { split: { splits: [
      { name: "A", amount: "33.33335" },
      { name: "B", amount: "66.66660" }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created
    assert_equal [ BigDecimal("33.3334"), BigDecimal("66.6666") ],
                 @entry.reload.child_entries.order(:name).map(&:amount)
  end

  test "rejects amounts that only sum to the parent before rounding" do
    params = { split: { splits: [
      { name: "A", amount: "33.33335" },
      { name: "B", amount: "66.66665" }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
    assert_not @entry.reload.split_parent?
  end

  test "returns 422 when a split element is not an object" do
    [ [ true ], [ nil ], [ "x" ], [ 1 ], [ [ { amount: "100" } ] ] ].each do |splits|
      post api_v1_transaction_split_url(@transaction), params: { split: { splits: splits } },
           headers: api_headers(@api_key), as: :json
      assert_response :unprocessable_entity, "splits: #{splits.inspect}"
      assert_equal "validation_failed", JSON.parse(response.body)["error"]
    end
    assert_not @entry.reload.split_parent?
  end

  test "a split read back and re-sent keeps each child's exclusion and exact amount" do
    params = { split: { splits: [
      { name: "Excluded", amount: "50.0049", excluded: true },
      { name: "Counted",  amount: "49.9951" }
    ] } }
    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created

    get api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)
    children = JSON.parse(response.body)["children"]
    assert_equal [ [ "Excluded", "50.0049", true ], [ "Counted", "49.9951", false ] ],
                 children.map { |c| c.values_at("name", "amount_decimal", "excluded") }

    resent = children.map { |c| { name: c["name"] == "Counted" ? "Renamed" : c["name"], amount: c["amount_decimal"], excluded: c["excluded"] } }
    patch api_v1_transaction_split_url(@transaction), params: { split: { splits: resent } },
          headers: api_headers(@api_key), as: :json
    assert_response :success

    assert_equal [ [ "Excluded", BigDecimal("50.0049"), true ], [ "Renamed", BigDecimal("49.9951"), false ] ],
                 @entry.reload.child_entries.order(:name).map { |c| [ c.name, c.amount, c.excluded ] }
  end

  test "returns 422 for amounts too large to store, even when they sum to the parent" do
    # The second is under the limit as sent and only reaches it once rounded.
    [ "1#{"0" * 20}", "999999999999999.99995" ].each do |huge|
      params = { split: { splits: [
        { name: "A", amount: huge },
        { name: "B", amount: "-#{huge}" },
        { name: "C", amount: @entry.amount.to_s }
      ] } }

      post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
      assert_response :unprocessable_entity, "amount: #{huge}"
      assert_equal "split amount is out of range", JSON.parse(response.body)["message"], "amount: #{huge}"
      assert_not @entry.reload.split_parent?
    end
  end

  test "accepts the largest amount the column can store" do
    max = "999999999999999.9999"
    params = { split: { splits: [
      { name: "A", amount: max },
      { name: "B", amount: "-#{max}" },
      { name: "C", amount: @entry.amount.to_s }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created
  end

  test "a rejected replacement leaves the existing split untouched" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    assert_response :created
    before = @entry.reload.child_entries.order(:id).pluck(:id, :name, :amount)

    patch api_v1_transaction_split_url(@transaction), params: { split: { splits: [ { name: "Too small", amount: "1.00" } ] } },
          headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity

    assert_equal before, @entry.reload.child_entries.order(:id).pluck(:id, :name, :amount)
    assert @entry.excluded?, "parent stays excluded while still split"
  end

  test "showing a split does not query per child" do
    splits = 5.times.map { |i| { name: "Part #{i}", amount: (@entry.amount / 5).to_s } }
    post api_v1_transaction_split_url(@transaction), params: { split: { splits: splits } },
         headers: api_headers(@api_key), as: :json
    assert_response :created

    selects = ->(&block) do
      count = 0
      counter = ->(*, payload) { count += 1 if payload[:sql].start_with?("SELECT") && payload[:name] != "SCHEMA" }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end

    five = selects.call { get api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key) }
    assert_response :success

    patch api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    two = selects.call { get api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key) }

    assert_equal two, five, "query count must not grow with the number of children"
  end

  test "defaults a missing child name to the parent name" do
    params = { split: { splits: [
      { amount: (@entry.amount / 2).to_s },
      { amount: (@entry.amount / 2).to_s }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created
    assert_equal [ @entry.name, @entry.name ], @entry.reload.child_entries.map(&:name)
  end

  test "exposes the exact amount a client needs to replace a split" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    body = JSON.parse(response.body)
    assert_equal @entry.amount.to_s, body["amount_decimal"]
    assert body["amount_cents"].is_a?(Integer)
  end

  # Merchants and tags per child

  test "assigns merchants and tags to children" do
    merchant = merchants(:amazon)
    tag = tags(:one)
    params = { split: { splits: [
      { name: "Tagged", amount: (@entry.amount / 2).to_s, merchant_id: merchant.id, tag_ids: [ tag.id ] },
      { name: "Plain",  amount: (@entry.amount / 2).to_s }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :created

    tagged = JSON.parse(response.body)["children"].find { |c| c["name"] == "Tagged" }
    assert_equal merchant.id, tagged.dig("merchant", "id")
    assert_equal [ tag.id ], tagged["tags"].map { |t| t["id"] }

    plain = @entry.reload.child_entries.find_by(name: "Plain").entryable
    assert_empty plain.tags
  end

  test "omitting merchant_id keeps the parent's merchant on the child" do
    @transaction.update!(merchant: merchants(:netflix))

    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    assert_response :created
    assert_equal [ merchants(:netflix).id ] * 2, @entry.reload.child_entries.map { |c| c.entryable.merchant_id }
  end

  test "a split read back and re-sent keeps each child's merchant and tags" do
    # Splits made in the web dialog or by a split rule can carry their own merchant and tags.
    @entry.split!([
      { name: "Books", amount: @entry.amount / 2, merchant_id: merchants(:amazon).id, tag_ids: [ tags(:one).id, tags(:two).id ] },
      { name: "Rest",  amount: @entry.amount / 2 }
    ])

    get api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)
    assert_response :success
    children = JSON.parse(response.body)["children"]

    resent = children.map do |c|
      { name: c["name"], amount: c["amount_decimal"], excluded: c["excluded"],
        merchant_id: c.dig("merchant", "id"), tag_ids: c["tags"].map { |t| t["id"] } }
    end
    patch api_v1_transaction_split_url(@transaction), params: { split: { splits: resent } },
          headers: api_headers(@api_key), as: :json
    assert_response :success

    books = @entry.reload.child_entries.find_by(name: "Books").entryable
    assert_equal merchants(:amazon).id, books.merchant_id
    assert_equal [ tags(:one).id, tags(:two).id ].sort, books.tag_ids.sort
  end

  test "rejects a merchant from another family" do
    other_family = Family.create!(name: "Other", currency: "USD", locale: "en", date_format: "%m-%d-%Y")
    foreign = FamilyMerchant.create!(family: other_family, name: "Foreign shop", color: "#000000")
    params = { split: { splits: [
      { name: "A", amount: (@entry.amount / 2).to_s, merchant_id: foreign.id },
      { name: "B", amount: (@entry.amount / 2).to_s }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
    assert_not @entry.reload.split_parent?
  end

  test "rejects a tag belonging to another family" do
    other_family = Family.create!(name: "Other", currency: "USD", locale: "en", date_format: "%m-%d-%Y")
    foreign = other_family.tags.create!(name: "Foreign")
    params = { split: { splits: [
      { name: "A", amount: (@entry.amount / 2).to_s, tag_ids: [ tags(:one).id, foreign.id ] },
      { name: "B", amount: (@entry.amount / 2).to_s }
    ] } }

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
    assert_not @entry.reload.split_parent?
  end

  test "rejects a foreign merchant when replacing a split" do
    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    before = @entry.reload.child_entries.order(:id).pluck(:id)

    other_family = Family.create!(name: "Other", currency: "USD", locale: "en", date_format: "%m-%d-%Y")
    foreign = FamilyMerchant.create!(family: other_family, name: "Foreign shop", color: "#000000")
    params = halves
    params[:split][:splits][0][:merchant_id] = foreign.id

    patch api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
    assert_equal before, @entry.reload.child_entries.order(:id).pluck(:id)
  end

  test "rejects a provider merchant the user has no transaction with" do
    stranger = ProviderMerchant.create!(name: "Unseen Shop", source: "plaid", provider_merchant_id: "api-split-unseen")
    params = halves
    params[:split][:splits][0][:merchant_id] = stranger.id

    post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
    assert_not @entry.reload.split_parent?
  end

  test "returns 422 when a category or merchant id is not a string" do
    [ { category_id: [ @family.categories.first.id ] }, { merchant_id: { id: merchants(:amazon).id } }, { merchant_id: 1 } ].each do |bad|
      params = halves
      params[:split][:splits][0].merge!(bad)

      post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
      assert_response :unprocessable_entity, bad.inspect
    end
    assert_not @entry.reload.split_parent?
  end

  test "returns 422 when tag_ids is not an array of ids" do
    [ tags(:one).id, [ { id: tags(:one).id } ], { id: tags(:one).id } ].each do |tag_ids|
      params = { split: { splits: [
        { name: "A", amount: (@entry.amount / 2).to_s, tag_ids: tag_ids },
        { name: "B", amount: (@entry.amount / 2).to_s }
      ] } }

      post api_v1_transaction_split_url(@transaction), params: params, headers: api_headers(@api_key), as: :json
      assert_response :unprocessable_entity, "tag_ids: #{tag_ids.inspect}"
    end
    assert_not @entry.reload.split_parent?
  end

  test "names the current reason when the transaction stops being splittable under the lock" do
    # A provider sync marked the transaction pending after the controller's own splittable? check
    # passed (stubbed here); split_once! sees it under the lock.
    Transaction.where(id: @transaction.id).update_all(extra: { "plaid" => { "pending" => true } })
    Transaction.any_instance.stubs(:splittable?).returns(true)

    post api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity
    assert_equal [ "Transaction is pending" ], JSON.parse(response.body)["errors"]
  end

  test "returns 401 without an API key" do
    get api_v1_transaction_split_url(@transaction)
    assert_response :unauthorized
  end

  test "returns 404 for an unknown transaction" do
    get api_v1_transaction_split_url(SecureRandom.uuid), headers: api_headers(@api_key)
    assert_response :not_found
  end

  test "returns 404 for a malformed transaction id" do
    get api_v1_transaction_split_url("not-a-uuid"), headers: api_headers(@api_key)
    assert_response :not_found
  end

  test "a split with a part booked to a person can't be replaced or removed" do
    children = @entry.split!([ { name: "Mine", amount: 60 }, { name: "Alex", amount: 40 } ])
    person = @family.counterparties.create!(name: "Alex", default_currency: @entry.currency, created_by: @user)
    leg = Counterparty::Assignment.new(children.last).update!(person, user: @user)

    patch api_v1_transaction_split_url(@transaction), params: halves, headers: api_headers(@api_key), as: :json
    assert_response :unprocessable_entity

    delete api_v1_transaction_split_url(@transaction), headers: api_headers(@api_key)
    assert_response :unprocessable_entity

    assert Entry.exists?(leg.id)
    assert_equal 2, @entry.reload.child_entries.count
  end
end
