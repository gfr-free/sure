require "test_helper"

# Opens each page of the web app once and fails when the same SQL statement
# runs again and again from the same line of code: an N+1 that grows with the
# family's data. The family gets at least three rows in each list first, since
# the fixtures alone often hold one or two and would hide it.
#
# Every GET route must be covered in PAGES or excluded with a reason, so a new
# page is checked from the start. See docs/llm-guides/performance.md.
class PageNPlusOneTest < ActionDispatch::IntegrationTest
  include EntriesTestHelper

  # The same statement from the same line this many times is still fine: a
  # page may legitimately ask twice (desktop and mobile copy of a partial).
  REPEAT_LIMIT = 2

  # controller#action => path, evaluated in the test after the data is set up.
  PAGES = {
    "pages#dashboard" => -> { root_path },
    "transactions#index" => -> { transactions_path },
    "transactions#show" => -> { transaction_path(@transaction_entry) },
    "transactions#new" => -> { new_transaction_path },
    "transactions#convert_to_trade" => -> { convert_to_trade_transaction_path(@investment_entry.transaction) },
    "transactions/filters#show" => -> { filters_transactions_path },
    "transactions/merchant_filters#show" => -> { transactions_merchant_filter_path },
    "transactions/categorizes#show" => -> { transactions_categorize_path },
    "transactions/bulk_updates#new" => -> { new_transactions_bulk_update_path },
    "transfers#new" => -> { new_transfer_path },
    "transfers#show" => -> { transfer_path(@transfer) },
    "transfer_matches#new" => -> { new_transaction_transfer_match_path(@transaction_entry) },
    "splits#new" => -> { new_transaction_split_path(@transaction_entry) },
    "category/dropdowns#show" => -> { category_dropdown_path(transaction_id: @transaction_entry.transaction.id) },
    "tag/dropdowns#show" => -> { tag_dropdown_path(entry_id: @transaction_entry.id) },
    "accounts#index" => -> { accounts_path },
    "accounts#new" => -> { new_account_path },
    "accounts#show" => -> { account_path(accounts(:depository)) },
    "accounts#sparkline" => -> { sparkline_account_path(accounts(:depository)) },
    "accountable_sparklines#show" => -> { accountable_sparkline_path("depository") },
    "accounts#logo_options" => -> { logo_options_account_path(accounts(:depository)) },
    "account_sharings#show" => -> { account_sharing_path(accounts(:depository)) },
    "account_statements#index" => -> { account_statements_path },
    "depositories#new" => -> { new_depository_path },
    "depositories#edit" => -> { edit_depository_path(accounts(:depository)) },
    "credit_cards#edit" => -> { edit_credit_card_path(accounts(:credit_card)) },
    "investments#edit" => -> { edit_investment_path(accounts(:investment)) },
    "loans#edit" => -> { edit_loan_path(accounts(:loan)) },
    "properties#edit" => -> { edit_property_path(accounts(:property)) },
    "properties#balances" => -> { balances_property_path(accounts(:property)) },
    "vehicles#edit" => -> { edit_vehicle_path(accounts(:vehicle)) },
    "cryptos#edit" => -> { edit_crypto_path(accounts(:crypto)) },
    "other_assets#edit" => -> { edit_other_asset_path(accounts(:other_asset)) },
    "other_liabilities#edit" => -> { edit_other_liability_path(accounts(:other_liability)) },
    "holdings#index" => -> { holdings_path(account_id: accounts(:investment).id) },
    "holdings#show" => -> { holding_path(@holding) },
    "trades#show" => -> { trade_path(@trade_entry) },
    "trades#new" => -> { new_trade_path(account_id: accounts(:investment).id) },
    "valuations#show" => -> { valuation_path(@valuation_entry) },
    "valuations#new" => -> { new_valuation_path(account_id: accounts(:property).id) },
    "portfolios#show" => -> { portfolio_path },
    "family_exports#new" => -> { new_family_export_path },
    "budgets#show" => -> { budget_path(budgets(:one)) },
    "budgets#edit" => -> { edit_budget_path(budgets(:one)) },
    "budgets#picker" => -> { picker_budgets_path },
    "budget_categories#index" => -> { budget_budget_categories_path(budgets(:one)) },
    "reports#index" => -> { reports_path },
    "reports#print" => -> { print_reports_path },
    "reports#picker" => -> { picker_reports_path },
    "categories#index" => -> { categories_path },
    "categories#new" => -> { new_category_path },
    "categories#edit" => -> { edit_category_path(categories(:food_and_drink)) },
    "categories#merge" => -> { merge_categories_path },
    "category/deletions#new" => -> { new_category_deletion_path(categories(:food_and_drink)) },
    "tags#index" => -> { tags_path },
    "tags#new" => -> { new_tag_path },
    "tags#edit" => -> { edit_tag_path(tags(:one)) },
    "tag/deletions#new" => -> { new_tag_deletion_path(tags(:one)) },
    "family_merchants#index" => -> { family_merchants_path },
    "family_merchants#merge" => -> { merge_family_merchants_path },
    "merchants#show" => -> { merchant_path(merchants(:netflix)) },
    "rules#index" => -> { rules_path },
    "rules#new" => -> { new_rule_path(resource_type: "transaction") },
    "rules#edit" => -> { edit_rule_path(rules(:one)) },
    "recurring_transactions#index" => -> { recurring_transactions_path },
    "recurring_transactions#edit" => -> { edit_recurring_transaction_path(recurring_transactions(:netflix_subscription)) },
    "bills#index" => -> { bills_path },
    "insights#index" => -> { insights_path },
    "auto_matches#index" => -> { auto_matches_path },
    "imports#index" => -> { imports_path },
    "imports#new" => -> { new_import_path },
    "goals#index" => -> { goals_path },
    "goals#new" => -> { new_goal_path },
    "goals#show" => -> { goal_path(goals(:emergency_fund)) },
    "goals#edit" => -> { edit_goal_path(goals(:emergency_fund)) },
    "chats#index" => -> { chats_path },
    "chats#show" => -> { chat_path(chats(:one)) },
    "family_exports#index" => -> { family_exports_path },
    "settings/profiles#show" => -> { settings_profile_path },
    "settings/preferences#show" => -> { settings_preferences_path },
    "settings/providers#show" => -> { settings_providers_path },
    "settings/appearances#show" => -> { settings_appearance_path },
    "settings/securities#show" => -> { settings_security_path },
    "settings/api_keys#index" => -> { settings_api_keys_path },
    "settings/ai_prompts#show" => -> { settings_ai_prompts_path },
    "settings/llm_usages#show" => -> { settings_llm_usage_path },
    "sync_schedules#edit" => -> { edit_sync_schedule_path(syncable_type: "PlaidItem", syncable_id: plaid_items(:one).id) }
  }.freeze

  # Repeats that are allowed on a page, by the file that runs them. A repeat
  # that is by design says why and may also not occur (a warm cache can save
  # it). A known N+1 waits for its fix and its entry goes with it: a "known:"
  # entry that no longer repeats fails the test, so the list cannot go stale.
  ALLOWED_REPEATS = {
    "pages#dashboard" => {
      "app/models/income_statement/totals.rb" => "by design: one total per dashboard widget and period"
    },
    "reports#index" => {
      "app/models/income_statement/totals.rb" => "by design: one total per report period",
      "app/models/balance/chart_series_builder.rb" => "by design: one series per chart"
    },
    "reports#print" => {
      "app/models/balance/chart_series_builder.rb" => "by design: one series per chart"
    },
    "accounts#new" => {
      "app/models/setting.rb" => "by design: one lookup per setting key"
    },
    "budgets#show" => {
      "app/models/budget.rb" => "by design: the first visit of a month creates its budget categories once"
    },
    "transactions#index" => {
      "app/models/transaction/activity_security_preloader.rb" => "known: loads the page's entries again per preload step"
    },
    "holdings#show" => {
      "app/views/holdings/show.html.erb" => "known: loads each trade of the history on its own"
    },
    "credit_cards#edit" => {
      "app/models/account/linkable.rb" => "known: looks up the account's provider once per provider type"
    },
    "rules#new" => {
      "app/models/family.rb" => "known: builds the merchant list once per merchant picker"
    },
    "rules#edit" => {
      "app/models/family.rb" => "known: builds the merchant list once per merchant picker"
    },
    "recurring_transactions#edit" => {
      "app/models/account/logoable.rb" => "known: account picker loads each account's logo on its own",
      "app/models/account/linkable.rb" => "known: account picker checks each account's link on its own"
    },
    "accounts#index" => {
      "app/controllers/accounts_controller.rb" => "known: logos and providers per provider item",
      "app/models/trade_republic_item.rb" => "known: account counts per provider item",
      "app/models/trade_republic_account.rb" => "known: linked account per provider account",
      "app/models/trading212_item.rb" => "known: account counts per provider item",
      "app/models/concerns/syncable.rb" => "known: sync status per account",
      "app/views/trading212_items/_trading212_item.html.erb" => "known: latest sync per provider item",
      "app/views/trade_republic_items/_trade_republic_item.html.erb" => "known: latest sync per provider item"
    },
    "settings/providers#show" => {
      "app/controllers/settings/providers_controller.rb" => "known: latest sync per provider type",
      "app/models/concerns/syncable.rb" => "known: sync status per connection",
      "app/models/trade_republic_item.rb" => "known: account counts per provider item"
    }
  }.freeze

  # Pages that only answer a Turbo frame request (they redirect otherwise).
  FRAME_PAGES = %w[accounts#logo_options].freeze

  # Routes this test does not open, by controller#action prefix or pattern.
  EXCLUDED = {
    %r{\Aapi/} => "JSON API, covered by its own request tests",
    %r{\A(active_storage|action_mailbox|rails|doorkeeper|turbo)/} => "framework routes",
    /\A(oauth|lookbooks|view_components_system_test|pwa|mcp)/ => "not app pages (OAuth, previews, manifest, MCP)",
    %r{\Aadmin/} => "super-admin screens, not family data",
    /_items#/ => "bank and broker connection screens; they call the provider's API",
    /\A(sessions|registrations|password_resets|passwords|email_confirmations|mfa|oidc_accounts|users)#/ => "sign-in and account security flows",
    /\A(onboardings|subscriptions|plans)#/ => "onboarding and billing steps",
    /\Ainvitations#|\Ainvite_codes#/ => "invitation flows",
    /\Apages#(intro|privacy|terms|feedback|changelog|redis_configuration_error)\z/ => "static or external pages",
    /\A(archived_exports|bills_feeds|family_exports#download|import\/uploads#sample_csv|reports#export_transactions|transaction_attachments)/ => "file downloads",
    %r{\Aimport/|\Aimports#(show|summary)} => "import wizard steps; each needs an import in that step",
    /#new_logo_options\z|#confirm_unlink\z|#select_provider\z/ => "account linking steps for provider accounts",
    /\Asettings\/(background_jobs|debugs|guides|mcp|payments|classifiers)#|\Asettings\/providers#connect_form|\Asettings\/api_keys#(new|show)/ => "admin, setup or provider-specific settings",
    /\A(depositories|credit_cards|investments|loans|properties|vehicles|cryptos|other_assets|other_liabilities)#new\z|\Aproperties#address/ => "empty account forms like depositories#new",
    /\A(holdings|recurring_transactions|categories|family_merchants|rule_groups|goal_pledges|chats)#new\z|\A(family_merchants|rule_groups|chats)#edit\z/ => "empty or single-record forms",
    /\Arules#confirm|\Atransactions\/categorizes#preview_rule|\Atransactions#name_suggestions|\Agoals#consume|\Asplits#edit|\Apending_duplicate_merges#new/ => "steps that need a prior action (rule run, split, duplicate)",
    /\A(bills|bills\/smart_configurations|recurring_occurrences|budget_categories|account_statements)#show/ => "detail drawers of rows the fixtures do not hold",
    /\A(cash_flows#show|securities#index|settings\/hostings#show|budgets#index|exchange_rates|currencies|release_highlights|reports#google_sheets_instructions|web_push_subscriptions)/ => "redirects, JSON, self-hosting-only or static help"
  }.freeze

  test "pages do not repeat the same query from the same line" do
    seed_lists
    user = users(:family_admin)
    user.update!(preferences: (user.preferences || {}).merge("preview_features_enabled" => true))
    sign_in user

    not_opened = []
    stale = []
    failures = PAGES.filter_map do |action, path_proc|
      path = instance_exec(&path_proc)
      headers = FRAME_PAGES.include?(action) ? { "Turbo-Frame" => "page_n_plus_one" } : {}
      repeats = repeated_queries { get path, headers: headers }
      not_opened << "#{action} #{path}: #{response.status}" unless response.successful?
      allowed = ALLOWED_REPEATS.fetch(action, {})
      files = repeats.keys.map { |(site, _)| site.sub(/:\d+\z/, "") }
      known = allowed.select { |_, reason| reason.start_with?("known:") }.keys
      stale.concat((known - files).map { |file| "#{action} #{file}" })
      repeats = repeats.reject { |(site, _), _| allowed.key?(site.sub(/:\d+\z/, "")) }
      next if repeats.empty?

      "#{action} #{path}\n" + repeats.map { |(site, shape), count| "  #{count}x #{site}: #{shape.truncate(160)}" }.join("\n")
    end

    assert_empty not_opened, "These pages did not open:\n#{not_opened.join("\n")}"
    assert_empty stale, "These ALLOWED_REPEATS entries no longer repeat; remove them:\n#{stale.join("\n")}"
    assert_empty failures, <<~MSG
      These pages run the same query once per row (an N+1). Preload the
      association or load the data once for the whole list.

      #{failures.join("\n\n")}
    MSG
  end

  test "every page is checked or excluded with a reason" do
    unlisted = get_routes.reject do |action|
      PAGES.key?(action) || EXCLUDED.keys.any? { |pattern| pattern.match?(action) }
    end

    assert_empty unlisted, <<~MSG
      These GET routes are neither in PageNPlusOneTest::PAGES nor excluded.
      Add the page to PAGES (preferred) or exclude it with a reason.

      #{unlisted.join("\n")}
    MSG
  end

  private
    def get_routes
      Rails.application.routes.routes.filter_map do |route|
        next unless route.verb.to_s.include?("GET")
        controller = route.defaults[:controller]
        next unless controller
        "#{controller}##{route.defaults[:action]}"
      end.uniq.sort
    end

    # Groups the page's statements by the app line that ran them and by their
    # shape with values blanked, and returns the groups over the limit.
    def repeated_queries
      seen = Hash.new(0)
      callback = lambda do |_name, _started, _finished, _id, payload|
        next if payload[:cached] || %w[SCHEMA TRANSACTION].include?(payload[:name])

        seen[[ query_site, query_shape(payload[:sql]) ]] += 1
      end
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
      seen.select { |_, count| count > REPEAT_LIMIT }
    end

    def query_shape(sql)
      sql.squish
        .gsub(/'(?:[^']|'')*'/, "?")
        .gsub(/\$\d+|\b\d+(\.\d+)?\b/, "?")
        .gsub(/\((?:\?\s*,\s*)+\?\)/, "(?)")
    end

    def query_site
      app = Rails.root.join("app").to_s
      location = caller_locations.find { |frame| frame.path.start_with?(app) }
      location ? "#{location.path.delete_prefix("#{Rails.root}/")}:#{location.lineno}" : "(outside app)"
    end

    # At least three rows in each list a page renders.
    def seed_lists
      depository = accounts(:depository)
      investment = accounts(:investment)
      category = categories(:food_and_drink)

      entries = 3.times.map do |i|
        create_transaction(account: depository, amount: 10 + i, date: Date.current - i, name: "Row #{i}",
          category: category, merchant: merchants(:netflix))
      end
      entries.each { |entry| entry.transaction.update!(tags: Tag.where(family: depository.family).to_a) }
      @transaction_entry = entries.first

      3.times do |i|
        create_transfer(from_account: depository, to_account: accounts(:credit_card), amount: 20 + i, date: Date.current - i)
      end
      @transfer = Transfer.joins(inflow_transaction: :entry).where(entries: { account_id: accounts(:credit_card).id }).first

      security = securities(:aapl)
      @trade_entry = 3.times.map do |i|
        create_trade(security, account: investment, qty: 1 + i, date: Date.current - 3 - i, price: 100 + i)
      end.first
      3.times do |i|
        investment.holdings.create!(security: security, date: Date.current - 30 - i, qty: 10, price: 200, amount: 2000, currency: "USD")
      end
      @holding = investment.holdings.where(security: security).order(date: :desc).first

      @investment_entry = create_transaction(account: investment, amount: 50, name: "Dividend")

      @valuation_entry = 3.times.map do |i|
        create_valuation(account: accounts(:property), amount: 500_000 + i, date: Date.current - 10 - i)
      end.first
    end
end
