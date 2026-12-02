require "test_helper"

class EntrySplitTest < ActiveSupport::TestCase
  include EntriesTestHelper

  setup do
    @entry = create_transaction(
      amount: 100,
      name: "Grocery Store",
      account: accounts(:depository),
      category: categories(:food_and_drink)
    )
  end

  test "split! creates child entries with correct amounts and marks parent excluded" do
    splits = [
      { name: "Groceries", amount: 70, category_id: categories(:food_and_drink).id },
      { name: "Household", amount: 30, category_id: nil }
    ]

    children = @entry.split!(splits)

    assert_equal 2, children.size
    assert_equal 70, children.first.amount
    assert_equal 30, children.last.amount
    assert @entry.reload.excluded?
    assert @entry.split_parent?
  end

  test "split! locks only the fields a split sets when asked to" do
    merchant = @entry.account.family.merchants.create!(name: "Lock merchant", type: "FamilyMerchant")
    splits = [
      { name: "Groceries", amount: 70, category_id: categories(:food_and_drink).id, merchant_id: merchant.id },
      { name: "Household", amount: 30, category_id: nil }
    ]

    locked, unlocked = @entry.split!(splits, lock_attributes: true).map(&:transaction)

    assert_equal %w[category_id merchant_id], locked.locked_attributes.keys.sort
    assert_empty unlocked.locked_attributes
  end

  test "split! locks nothing by default" do
    children = @entry.split!([
      { name: "Groceries", amount: 70, category_id: categories(:food_and_drink).id },
      { name: "Household", amount: 30, category_id: nil }
    ])

    assert children.all? { |child| child.transaction.locked_attributes.empty? }
  end

  test "split! locks own merchants and passes a hand-picked parent merchant's lock on to parts that keep it" do
    parent_merchant = @entry.account.family.merchants.create!(name: "Picked merchant", type: "FamilyMerchant")
    other_merchant = @entry.account.family.merchants.create!(name: "Other merchant", type: "FamilyMerchant")
    @entry.transaction.update!(merchant: parent_merchant)
    @entry.transaction.lock_attr!(:merchant_id)

    kept_prefill, inherited, own = @entry.split!([
      { name: "Kept prefill", amount: 50, merchant_id: parent_merchant.id },
      { name: "Inherited", amount: 30 },
      { name: "Own", amount: 20, merchant_id: other_merchant.id }
    ]).map(&:transaction)

    assert kept_prefill.locked?(:merchant_id)
    assert inherited.locked?(:merchant_id)
    assert own.locked?(:merchant_id), "a merchant of the part's own is locked even when the split doesn't lock"
  end

  test "split! does not lock a kept parent merchant the parent never locked" do
    parent_merchant = @entry.account.family.merchants.create!(name: "Synced merchant", type: "FamilyMerchant")
    other_merchant = @entry.account.family.merchants.create!(name: "Chosen merchant", type: "FamilyMerchant")
    @entry.transaction.update!(merchant: parent_merchant)

    kept_prefill, own = @entry.split!([
      { name: "Kept prefill", amount: 70, merchant_id: parent_merchant.id },
      { name: "Own", amount: 30, merchant_id: other_merchant.id }
    ], lock_attributes: true).map(&:transaction)

    assert_not kept_prefill.locked?(:merchant_id)
    assert own.locked?(:merchant_id)
  end

  test "resplit! keeps each part's own merchant lock state" do
    rule_merchant = @entry.account.family.merchants.create!(name: "Rule merchant", type: "FamilyMerchant")
    picked_merchant = @entry.account.family.merchants.create!(name: "Picked merchant", type: "FamilyMerchant")
    new_merchant = @entry.account.family.merchants.create!(name: "New merchant", type: "FamilyMerchant")
    ruled, picked = @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    ruled.transaction.update!(merchant: rule_merchant)
    picked.transaction.update!(merchant: picked_merchant)
    picked.transaction.lock_attr!(:merchant_id)

    assert @entry.resplit!([
      { part_id: ruled.id, name: "A", amount: 50, merchant_id: rule_merchant.id },
      { part_id: picked.id, name: "B", amount: 30, merchant_id: picked_merchant.id },
      { name: "C", amount: 20, merchant_id: new_merchant.id }
    ])

    assert_equal({ "A" => false, "B" => true, "C" => true }, merchant_locks)
  end

  test "resplit! locks a merchant picked for a part even when another part has it unlocked" do
    rule_merchant = @entry.account.family.merchants.create!(name: "Rule merchant", type: "FamilyMerchant")
    other_merchant = @entry.account.family.merchants.create!(name: "Other merchant", type: "FamilyMerchant")
    ruled, other = @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    ruled.transaction.update!(merchant: rule_merchant)
    other.transaction.update!(merchant: other_merchant)

    assert @entry.resplit!([
      { part_id: ruled.id, name: "A", amount: 60, merchant_id: rule_merchant.id },
      { part_id: other.id, name: "B", amount: 40, merchant_id: rule_merchant.id }
    ])

    assert_equal({ "A" => false, "B" => true }, merchant_locks)
  end

  test "resplit! doesn't pass one part's merchant lock on to another part with the same merchant" do
    shared_merchant = @entry.account.family.merchants.create!(name: "Shared merchant", type: "FamilyMerchant")
    locked, open = @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    locked.transaction.update!(merchant: shared_merchant)
    locked.transaction.lock_attr!(:merchant_id)
    open.transaction.update!(merchant: shared_merchant)

    assert @entry.resplit!([
      { part_id: locked.id, name: "A", amount: 70, merchant_id: shared_merchant.id },
      { part_id: open.id, name: "B", amount: 30, merchant_id: shared_merchant.id }
    ])

    assert_equal({ "A" => true, "B" => false }, merchant_locks)
  end

  test "resplit! ignores a part_id that isn't one of the parent's parts" do
    rule_merchant = @entry.account.family.merchants.create!(name: "Rule merchant", type: "FamilyMerchant")
    @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    foreign = entries(:transaction)
    foreign.transaction.update!(merchant: rule_merchant)

    assert @entry.resplit!([
      { part_id: foreign.id, name: "A", amount: 60, merchant_id: rule_merchant.id },
      { name: "B", amount: 40 }
    ])

    assert_equal({ "A" => true, "B" => false }, merchant_locks)
  end

  test "resplit! keeps passing the parent's merchant lock on" do
    parent_merchant = @entry.account.family.merchants.create!(name: "Picked merchant", type: "FamilyMerchant")
    @entry.transaction.update!(merchant: parent_merchant)
    @entry.transaction.lock_attr!(:merchant_id)
    @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])

    assert @entry.resplit!([
      { name: "A", amount: 50, merchant_id: parent_merchant.id },
      { name: "B", amount: 50, merchant_id: parent_merchant.id }
    ])

    assert @entry.reload.child_entries.all? { |child| child.transaction.locked?(:merchant_id) }
  end

  test "split! supports a per-split merchant override, falling back to the parent's merchant" do
    parent_merchant = @entry.account.family.merchants.create!(name: "Parent merchant", type: "FamilyMerchant")
    split_merchant = @entry.account.family.merchants.create!(name: "Split merchant", type: "FamilyMerchant")
    @entry.transaction.update!(merchant: parent_merchant)

    splits = [
      { name: "Groceries", amount: 70, merchant_id: split_merchant.id },
      { name: "Household", amount: 30 }
    ]

    children = @entry.split!(splits)

    assert_equal split_merchant.id, children.first.transaction.merchant_id
    assert_equal parent_merchant.id, children.last.transaction.merchant_id
  end

  test "split! without inherit_merchant leaves a split without merchant_id without a merchant" do
    parent_merchant = @entry.account.family.merchants.create!(name: "Parent merchant", type: "FamilyMerchant")
    @entry.transaction.update!(merchant: parent_merchant)

    children = @entry.split!([ { name: "Groceries", amount: 70 }, { name: "Household", amount: 30, merchant_id: parent_merchant.id } ], inherit_merchant: false)

    assert_nil children.first.transaction.merchant_id
    assert_equal parent_merchant.id, children.last.transaction.merchant_id
  end

  test "split! supports per-split tags" do
    tag_one = @entry.account.family.tags.create!(name: "Tag one")
    tag_two = @entry.account.family.tags.create!(name: "Tag two")

    splits = [
      { name: "Groceries", amount: 70, tag_ids: [ tag_one.id, tag_two.id ] },
      { name: "Household", amount: 30 }
    ]

    children = @entry.split!(splits)

    assert_equal [ tag_one, tag_two ].sort_by(&:id), children.first.transaction.tags.sort_by(&:id)
    assert_equal [], children.last.transaction.tags
  end

  test "split! rejects when amounts don't sum to parent" do
    splits = [
      { name: "Part 1", amount: 60, category_id: nil },
      { name: "Part 2", amount: 30, category_id: nil }
    ]

    assert_raises(ActiveRecord::RecordInvalid) do
      @entry.split!(splits)
    end
  end

  test "split! allows mixed positive and negative amounts that sum to parent" do
    splits = [
      { name: "Main expense", amount: 130, category_id: nil },
      { name: "Refund", amount: -30, category_id: nil }
    ]

    children = @entry.split!(splits)

    assert_equal 2, children.size
    assert_equal 130, children.first.amount
    assert_equal(-30, children.last.amount)
  end

  test "cannot split transfers" do
    transfer = create_transfer(
      from_account: accounts(:depository),
      to_account: accounts(:credit_card),
      amount: 100
    )
    outflow_transaction = transfer.outflow_transaction

    refute outflow_transaction.splittable?
  end

  test "cannot split already-split parent" do
    @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    refute @entry.entryable.splittable?
  end

  test "cannot split child entry" do
    children = @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    refute children.first.entryable.splittable?
  end

  test "unsplit! removes children and restores parent" do
    @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    assert @entry.reload.excluded?
    assert_equal 2, @entry.child_entries.count

    @entry.unsplit!

    refute @entry.reload.excluded?
    assert_equal 0, @entry.child_entries.count
  end

  test "parent deletion cascades to children" do
    @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    child_ids = @entry.child_entries.pluck(:id)

    @entry.destroy!

    assert_empty Entry.where(id: child_ids)
  end

  test "individual child deletion is blocked" do
    children = @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    refute children.first.destroy
    assert children.first.persisted?
  end

  test "split parent cannot be un-excluded" do
    @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    @entry.reload
    @entry.excluded = false
    refute @entry.valid?
    assert_includes @entry.errors[:excluded], "cannot be toggled off for a split transaction"
  end

  test "excluding_split_parents scope excludes parents with children" do
    @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    scope = Entry.excluding_split_parents.where(account: accounts(:depository))
    refute_includes scope.pluck(:id), @entry.id
    assert_includes scope.pluck(:id), @entry.child_entries.first.id
  end

  test "children inherit parent's account, date, and currency" do
    children = @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    children.each do |child|
      assert_equal @entry.account_id, child.account_id
      assert_equal @entry.date, child.date
      assert_equal @entry.currency, child.currency
    end
  end

  test "split_parent? returns true when entry has children" do
    refute @entry.split_parent?

    @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    assert @entry.split_parent?
  end

  test "split_child? returns true for child entries" do
    children = @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil },
      { name: "Part 2", amount: 50, category_id: nil }
    ])

    assert children.first.split_child?
    refute @entry.split_child?
  end

  test "split! creates child entries with excluded: true when specified" do
    splits = [
      { name: "Part 1", amount: 50, category_id: nil, excluded: true },
      { name: "Part 2", amount: 50, category_id: nil, excluded: false }
    ]

    children = @entry.split!(splits)

    assert_equal 2, children.size
    assert children.first.excluded?
    refute children.last.excluded?
  end

  test "split! properly casts excluded from string values" do
    splits = [
      { name: "Part 1", amount: 50, category_id: nil, excluded: "true" },
      { name: "Part 2", amount: 50, category_id: nil, excluded: "false" }
    ]

    children = @entry.split!(splits)

    assert children.first.excluded?
    refute children.last.excluded?
  end

  test "excluded split children are excluded from balance calculations" do
    @entry.split!([
      { name: "Part 1", amount: 50, category_id: nil, excluded: true },
      { name: "Part 2", amount: 50, category_id: nil, excluded: false }
    ])

    # Parent is always excluded for splits
    assert @entry.reload.excluded?

    # Excluded child should be filtered out by where(excluded: false)
    excluded_child = @entry.child_entries.find { |c| c.name == "Part 1" }
    non_excluded_child = @entry.child_entries.find { |c| c.name == "Part 2" }

    assert excluded_child.excluded?
    refute non_excluded_child.excluded?

    # where(excluded: false) should only include the non-excluded child
    visible_entries = Entry.where(id: @entry.child_entries.map(&:id)).where(excluded: false)
    assert_includes visible_entries.pluck(:id), non_excluded_child.id
    refute_includes visible_entries.pluck(:id), excluded_child.id
  end

  test "split_once! splits an entry that is not yet split and returns the parts" do
    parts = @entry.split_once!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    assert_equal 2, @entry.reload.child_entries.count
    assert_equal %w[A B], parts.map(&:name)
  end

  test "finish_user_created! treats each split part like a transaction a person created" do
    merchant = @entry.account.family.merchants.create!(name: "Finish merchant", type: "FamilyMerchant")
    parts = @entry.split_once!([
      { name: "A", amount: 60, category_id: categories(:food_and_drink).id, merchant_id: merchant.id, tag_ids: [ tags(:one).id ] },
      { name: "B", amount: 40 }
    ])
    Rule.expects(:apply_immediately_later).with(@entry.account.family, parts.map(&:entryable_id)).once

    Entry.finish_user_created!(parts)

    tagged, plain = parts.map(&:reload)
    assert_includes tagged.locked_attributes.keys, "name"
    assert_equal %w[category_id merchant_id tag_ids], (tagged.transaction.locked_attributes.keys & %w[category_id kind merchant_id tag_ids]).sort
    assert_not plain.transaction.locked?(:tag_ids)
    assert parts.all?(&:user_modified?)
  end

  test "finish_user_created! doesn't lock what a part took from its parent" do
    parent_merchant = @entry.account.family.merchants.create!(name: "Parent merchant", type: "FamilyMerchant")
    @entry.transaction.update!(merchant: parent_merchant, kind: "one_time")
    parts = @entry.split_once!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])

    Entry.finish_user_created!(parts)

    part = parts.first.reload
    assert_equal parent_merchant, part.transaction.merchant
    assert_equal "one_time", part.transaction.kind
    assert_not part.transaction.locked?(:merchant_id)
    assert_not part.transaction.locked?(:kind)
    assert_not part.locked?(:date)
    assert part.locked?(:name)
    assert part.locked?(:amount)
  end

  test "a part's merchant is locked when picked for the part, or when it keeps a merchant the parent locked" do
    parent_merchant = @entry.account.family.merchants.create!(name: "Parent merchant", type: "FamilyMerchant")
    own_merchant = @entry.account.family.merchants.create!(name: "Own merchant", type: "FamilyMerchant")
    @entry.transaction.update!(merchant: parent_merchant)
    finish = ->(parts) { Entry.finish_user_created!(parts) }

    sent_again, left_out, own = @entry.split_once!([
      { name: "Sent again", amount: 50, merchant_id: parent_merchant.id },
      { name: "Left out", amount: 30 },
      { name: "Own", amount: 20, merchant_id: own_merchant.id }
    ], &finish).map(&:reload)
    assert_not sent_again.transaction.locked?(:merchant_id), "an unchanged prefill of an unlocked parent merchant is no choice"
    assert_not left_out.transaction.locked?(:merchant_id)
    assert own.transaction.locked?(:merchant_id)
    assert_not own.transaction.locked?(:locked_attributes), "the lock list split! set is no choice of its own"

    @entry.unsplit!
    @entry.transaction.reload.lock_attr!(:merchant_id)
    kept, = @entry.reload.split_once!([
      { name: "Kept", amount: 60, merchant_id: parent_merchant.id },
      { name: "Rest", amount: 40 }
    ], &finish).map(&:reload)
    assert kept.transaction.locked?(:merchant_id), "a part keeps the lock of a merchant chosen for the parent"
  end

  test "a part whose row only sets name and amount locks nothing else, whatever the parent carries" do
    merchant = @entry.account.family.merchants.create!(name: "Parent merchant", type: "FamilyMerchant")
    @entry.update!(notes: "Parent note", reconciled_status: "cleared")
    @entry.transaction.update!(merchant: merchant, kind: "one_time", extra: { "exchange_rate" => "2" }, tags: [ tags(:one) ])
    parts = @entry.split_once!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ]) { |created| Entry.finish_user_created!(created) }

    # Where a part sits (its parent and its own entryable) is locked like on any create.
    placement = %w[entryable_id entryable_type parent_entry_id]
    part = parts.first.reload
    assert_equal %w[amount name], (part.locked_attributes.keys - placement).sort
    assert_empty part.transaction.locked_attributes.keys
  end

  test "a block given to split_once! runs inside the split, so its failure undoes the split" do
    assert_raises(ActiveRecord::RecordInvalid) do
      @entry.split_once!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ]) { raise ActiveRecord::RecordInvalid }
    end

    assert_not @entry.reload.split_parent?
    assert_not @entry.excluded?
  end

  test "finish_user_created! leaves user_modified alone when asked to" do
    parts = @entry.split_once!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])

    Entry.finish_user_created!(parts, user_modified: false)

    assert parts.map(&:reload).none?(&:user_modified?)
    assert parts.all? { |part| part.locked?(:name) }
  end

  test "split_once! skips an entry another caller split in the meantime" do
    stale = Entry.find(@entry.id)
    @entry.split!([ { name: "First", amount: 50 }, { name: "Run", amount: 50 } ])

    assert_not stale.split_once!([ { name: "Second", amount: 100 } ])
    assert_equal %w[First Run], @entry.reload.child_entries.order(:name).pluck(:name)
  end

  test "split_once! skips an entry excluded in the meantime" do
    stale = Entry.find(@entry.id)
    Entry.where(id: @entry.id).update_all(excluded: true)

    assert_not stale.split_once!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    assert_not @entry.reload.split_parent?
  end

  test "split_once! skips a transaction that became pending in the meantime" do
    stale = Entry.find(@entry.id)
    Transaction.where(id: @entry.entryable_id).update_all(extra: { "plaid" => { "pending" => true } })
    assert Transaction.find(@entry.entryable_id).pending?, "fixture must read as pending"

    assert_not stale.split_once!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    assert_not @entry.reload.split_parent?
  end

  test "split_once! skips a transaction that became a transfer in the meantime" do
    stale = Entry.find(@entry.id)
    Transaction.where(id: @entry.entryable_id).update_all(kind: "funds_movement")
    assert Transaction.find(@entry.entryable_id).transfer?, "fixture must read as a transfer"

    assert_not stale.split_once!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    assert_not @entry.reload.split_parent?
  end

  test "resplit! replaces the children of a split" do
    @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])

    assert @entry.resplit!([ { name: "C", amount: 30 }, { name: "D", amount: 70 } ])
    assert_equal %w[C D], @entry.reload.child_entries.order(:name).pluck(:name)
    assert @entry.excluded?
  end

  test "resplit! does not resurrect a split another caller removed" do
    @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    stale = Entry.find(@entry.id)
    @entry.unsplit!

    assert_not stale.resplit!([ { name: "C", amount: 30 }, { name: "D", amount: 70 } ])
    assert_not @entry.reload.split_parent?
    assert_not @entry.excluded?
  end

  test "unsplit_once! unsplits once and then reports nothing to do" do
    @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    stale = Entry.find(@entry.id)

    assert @entry.unsplit_once!
    assert_not stale.unsplit_once!
    assert_not @entry.reload.split_parent?
  end

  test "unsplit_once! refuses while a part is a confirmed transfer leg" do
    part = @entry.split!([ { name: "Principal", amount: 60 }, { name: "Interest", amount: 40 } ]).first
    link_split_part_to_loan(part)

    assert_raises(Entry::SplitPartTransferredError) { @entry.unsplit_once! }
    assert @entry.reload.split_parent?
    assert part.reload.transaction.transfer.present?
  end

  test "resplit! refuses while a part is a confirmed transfer leg" do
    part = @entry.split!([ { name: "Principal", amount: 60 }, { name: "Interest", amount: 40 } ]).first
    link_split_part_to_loan(part)

    assert_raises(Entry::SplitPartTransferredError) do
      @entry.resplit!([ { name: "C", amount: 30 }, { name: "D", amount: 70 } ])
    end
    assert_equal %w[Interest Principal], @entry.reload.child_entries.order(:name).pluck(:name)
  end

  test "unsplit_once! refuses while a part is the receiving leg of a confirmed transfer" do
    income = create_transaction(amount: -100, name: "Refund", account: accounts(:depository))
    part = income.split!([ { name: "A", amount: -60 }, { name: "B", amount: -40 } ]).first
    savings_entry = create_transaction(account: accounts(:investment), amount: 60, name: "Transfer out")
    Transfer.create!(inflow_transaction: part.transaction, outflow_transaction: savings_entry.transaction, status: "confirmed", amount: 60)

    assert_raises(Entry::SplitPartTransferredError) { income.unsplit_once! }
    assert income.reload.split_parent?
  end

  test "a pending transfer suggestion on a part does not block unsplitting" do
    part = @entry.split!([ { name: "Principal", amount: 60 }, { name: "Interest", amount: 40 } ]).first
    link_split_part_to_loan(part, status: "pending")

    assert @entry.unsplit_once!
    assert_not @entry.reload.split_parent?
  end

  test "deleting a split is refused while a part is a confirmed transfer leg" do
    part = @entry.split!([ { name: "Principal", amount: 60 }, { name: "Interest", amount: 40 } ]).first
    transfer = link_split_part_to_loan(part)

    assert_raises(Entry::SplitPartTransferredError) { @entry.destroy_unless_split_part_transferred! }
    assert Entry.exists?(@entry.id)
    assert Transfer.exists?(transfer.id)
  end

  test "deleting a split with only a pending transfer suggestion on a part removes it" do
    part = @entry.split!([ { name: "Principal", amount: 60 }, { name: "Interest", amount: 40 } ]).first
    link_split_part_to_loan(part, status: "pending")

    @entry.destroy_unless_split_part_transferred!

    assert_not Entry.exists?(@entry.id)
    assert_not Entry.exists?(part.id)
  end

  private

    def merchant_locks
      @entry.reload.child_entries.to_h { |child| [ child.name, child.transaction.locked?(:merchant_id) ] }
    end

  test "name_blank_splits names blank rows from the family's own category and merchant only" do
    family = @entry.account.family
    family.update!(auto_generate_transaction_names: true)
    other_family = families(:empty)
    foreign_category = other_family.categories.create!(name: "Foreign", color: "#000000")
    foreign_merchant = other_family.merchants.create!(name: "Foreign shop", type: "FamilyMerchant")
    user = users(:family_admin)

    named = @entry.name_blank_splits([
      { name: "", category_id: categories(:food_and_drink).id, merchant_id: merchants(:netflix).id },
      { name: nil, category_id: foreign_category.id, merchant_id: foreign_merchant.id },
      { name: "Kept", category_id: categories(:food_and_drink).id }
    ], user: user)

    assert_equal [ "Food & Drink - Netflix", "Grocery Store", "Kept" ], named.map { |split| split[:name] }
  end

  test "name_blank_splits leaves blank rows blank when the family does not generate names" do
    @entry.account.family.update!(auto_generate_transaction_names: false)

    named = @entry.name_blank_splits([ { name: "", category_id: categories(:food_and_drink).id } ], user: users(:family_admin))

    assert_equal [ "" ], named.map { |split| split[:name] }
  end

  test "split parts keep the parent's own exchange rate, so the balance counts them the same" do
    ExchangeRate.where(from_currency: "EUR", to_currency: "USD").delete_all
    parent = create_transaction(amount: 100, currency: "EUR", name: "Hotel")
    parent.entryable.update!(exchange_rate: 2)
    other_ids = parent.account.entries.where.not(id: parent.id).ids

    synced_total = -> {
      Balance::SyncCache.new(parent.account.reload).entries.reject { |e| other_ids.include?(e.id) }.sum(&:amount)
    }
    assert_equal 200, synced_total.call

    parts = parent.split!([ { name: "Room", amount: 70 }, { name: "Breakfast", amount: 30 } ])

    assert_equal [ 2.0, 2.0 ], parts.map { |part| part.transaction.reload.exchange_rate }
    assert_equal 200, synced_total.call
  end

  test "a parent rate that failed validation is not copied and doesn't block the split" do
    parent = create_transaction(amount: 100, currency: "EUR", name: "Hotel")
    parent.entryable.update_column(:extra, { "exchange_rate" => "abc", "exchange_rate_invalid" => true })

    parts = parent.reload.split!([ { name: "Room", amount: 70 }, { name: "Breakfast", amount: 30 } ])

    assert parts.all? { |part| part.transaction.extra.slice("exchange_rate", "exchange_rate_invalid").empty? }
  end

  test "split parts keep the parent's activity label and security" do
    security = securities(:aapl)
    parent = create_transaction(amount: -50, name: "Dividend")
    parent.entryable.update!(investment_activity_label: "Dividend", extra: { "security_id" => security.id })

    parts = parent.split!([ { name: "Gross", amount: -60 }, { name: "Withholding tax", amount: 10 } ]).map(&:transaction)

    assert_equal %w[Dividend Dividend], parts.map(&:investment_activity_label)
    assert_equal [ security.id ] * 2, parts.map(&:activity_security_id)
  end

  test "split parts keep the parent's manual and statement reconciliation" do
    statement = AccountStatement.create_from_upload!(
      family: @entry.account.family,
      account: @entry.account,
      file: uploaded_file(filename: "statement.csv", content_type: "text/csv")
    )
    reconciled_at = 2.days.ago.change(usec: 0)
    @entry.update!(reconciled_status: "cleared", reconciled_at: reconciled_at, reconciled_by_statement: statement)

    parts = @entry.split!([ { name: "Groceries", amount: 70 }, { name: "Household", amount: 30 } ])

    assert_equal %w[cleared cleared], parts.map(&:reconciled_status)
    assert_equal [ reconciled_at ] * 2, parts.map { |part| part.reload.reconciled_at }
    assert_equal [ statement.id ] * 2, parts.map(&:reconciled_by_statement_id)
  end

  test "split parts don't take the parent's provider data, references or edit state" do
    parent = create_transaction(amount: 100, name: "Bank row", external_id: "bank-1", source: "simplefin")
    parent.entryable.update!(
      external_id: "txn-1",
      provider_entry_reference: "ref-1",
      extra: { "simplefin" => { "pending" => false, "type" => "card" } }
    )
    parent.update!(user_modified: true)

    part = parent.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ]).first

    assert_nil part.external_id
    assert_nil part.source
    assert_not part.user_modified?
    assert_nil part.transaction.external_id
    assert_nil part.transaction.provider_entry_reference
    assert_not part.transaction.extra.key?("simplefin")
  end

  test "resplit! keeps each part's own merchant lock state" do
    rule_merchant = @entry.account.family.merchants.create!(name: "Rule merchant", type: "FamilyMerchant")
    picked_merchant = @entry.account.family.merchants.create!(name: "Picked merchant", type: "FamilyMerchant")
    new_merchant = @entry.account.family.merchants.create!(name: "New merchant", type: "FamilyMerchant")
    ruled, picked = @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    ruled.transaction.update!(merchant: rule_merchant)
    picked.transaction.update!(merchant: picked_merchant)
    picked.transaction.lock_attr!(:merchant_id)

    assert @entry.resplit!([
      { part_id: ruled.id, name: "A", amount: 50, merchant_id: rule_merchant.id },
      { part_id: picked.id, name: "B", amount: 30, merchant_id: picked_merchant.id },
      { name: "C", amount: 20, merchant_id: new_merchant.id }
    ])

    assert_equal({ "A" => false, "B" => true, "C" => true }, merchant_locks)
  end

  test "resplit! locks a merchant picked for a part even when another part has it unlocked" do
    rule_merchant = @entry.account.family.merchants.create!(name: "Rule merchant", type: "FamilyMerchant")
    other_merchant = @entry.account.family.merchants.create!(name: "Other merchant", type: "FamilyMerchant")
    ruled, other = @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    ruled.transaction.update!(merchant: rule_merchant)
    other.transaction.update!(merchant: other_merchant)

    assert @entry.resplit!([
      { part_id: ruled.id, name: "A", amount: 60, merchant_id: rule_merchant.id },
      { part_id: other.id, name: "B", amount: 40, merchant_id: rule_merchant.id }
    ])

    assert_equal({ "A" => false, "B" => true }, merchant_locks)
  end

  test "resplit! doesn't pass one part's merchant lock on to another part with the same merchant" do
    shared_merchant = @entry.account.family.merchants.create!(name: "Shared merchant", type: "FamilyMerchant")
    locked, open = @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    locked.transaction.update!(merchant: shared_merchant)
    locked.transaction.lock_attr!(:merchant_id)
    open.transaction.update!(merchant: shared_merchant)

    assert @entry.resplit!([
      { part_id: locked.id, name: "A", amount: 70, merchant_id: shared_merchant.id },
      { part_id: open.id, name: "B", amount: 30, merchant_id: shared_merchant.id }
    ])

    assert_equal({ "A" => true, "B" => false }, merchant_locks)
  end

  test "resplit! ignores a part_id that isn't one of the parent's parts" do
    rule_merchant = @entry.account.family.merchants.create!(name: "Rule merchant", type: "FamilyMerchant")
    @entry.split!([ { name: "A", amount: 60 }, { name: "B", amount: 40 } ])
    foreign = entries(:transaction)
    foreign.transaction.update!(merchant: rule_merchant)

    assert @entry.resplit!([
      { part_id: foreign.id, name: "A", amount: 60, merchant_id: rule_merchant.id },
      { name: "B", amount: 40 }
    ])

    assert_equal({ "A" => true, "B" => false }, merchant_locks)
  end

  private

    def merchant_locks
      @entry.reload.child_entries.to_h { |child| [ child.name, child.transaction.locked?(:merchant_id) ] }
    end
end
