### Problem

The account page rendered the full activity Filter menu (category, tag, merchant and account lists, plus a balance-update lookup) on every view, inside a popover that is closed by default. The transactions page already loads the same menu lazily. Separately, the period picker built its options from `Period.all`, which evaluates every preset's date range, and All Time's range queries the family's first activity on each render.

### Change

- The account page renders a lazy turbo frame (`account-activity-filter-menu`) that loads from a new `GET /accounts/:id/activity_filters` route when the popover opens. The endpoint uses the same `set_account` scope as `show`, so it is limited to accounts the user can see.
- Until the frame has loaded, the active filters are kept in the search form as hidden inputs (`UI::Account::ActivityFeed#active_filter_fields`). A search typed before opening the menu keeps them. The loaded menu replaces them with its own inputs.
- Once loaded, focus moves into the menu (`turbo:frame-load->DS--popover#focusFirstElement`), on the transactions page too. The loading placeholder is shared as `transactions/searches/_menu_loading`.
- The account menu also leaves out the attachment filter. The account activity search never applied it.
- `Period.key_options` lists `[key, short label]` without evaluating ranges. The period picker and `Period.as_options` use it. `UI::Account::Chart#period` reads `history_start_date` only for All Time.

### Tests

- The account page renders the lazy frame with the active filters as hidden inputs, and the endpoint renders the same filters as before (balance updates, reconcile status, excluded account, attachment and AI filters).
- The endpoint checks the active filters and returns 404 for an account in another family.
- `Period.key_options` never evaluates a range.
- System tests: a search typed before opening the menu keeps the active filters, the loaded menu applies a change, focus moves into it, and it loads again after a morph refresh.

### Measured

Production mode, demo data: warm account pages are 9 to 26 % faster (for example a checking account with 5,500 transactions 211 → 183 ms, a credit card 198 → 156 ms), with 4 to 6 queries fewer and about 40 KB less HTML per page.

### Manual test

Tested by hand on a self-hosted instance with real data, where this change has been running daily since 25 Nov 2026. No regressions observed.

### Note

#5466 adds hidden filter inputs to the transactions page's lazy menu for the same reason (keeping filters when searching before the menu has loaded). Both touch the same block in `transactions/searches/_form.html.erb`. Whichever lands second can reuse the other's approach, and I will take care of the merge if this one is second.
