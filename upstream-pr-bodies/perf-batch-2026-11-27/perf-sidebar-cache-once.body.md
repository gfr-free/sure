### Problem

`account_sidebar_tabs_cache_key` contained `sidebar_active_account_id`. Every account page therefore built and stored its own copy of the sidebar fragment (desktop and mobile), and every sync or data change invalidated all of them. The first visit to each account after a change rebuilt the whole sidebar. With ~30 accounts that rebuild was ~190 ms of a ~440 ms page.

### Change

- The cache key no longer includes the open account (version bumped to `account_sidebar_tabs_v13`). All pages share one cached sidebar.
- The server no longer marks the active account inside the cached fragment. Each account link carries `data-sidebar-account-id`. The layout puts the open account's id on `<body>`, outside the cache.
- A small inline script in the layout (with the CSP nonce) highlights that link and opens its group. It runs before the main content is parsed on a full load, and on `turbo:before-render` for Turbo visits and morph refreshes, so the marked sidebar is what gets painted. The existing scroll and group-state restoration finds the active account the same way as before (`data-active-account`).
- `sortable_list_controller` pauses Turbo prefetching while a row is grabbed with the keyboard and until its move is saved. Otherwise a page prefetched on hover could show the sidebar order from before the move.

What stays the same: what the sidebar shows, the "always expanded" preference, manual account order, and the per-user, per-share and per-locale parts of the cache key.

### Tests

- Controller: a second account page reuses the cached sidebar instead of writing a new one, its HTML is identical, and the open account travels in `data-sidebar-active-account-id`. A page outside an account carries an empty id.
- System tests (`test/system/sidebar_active_account_test.rb`): full load, Turbo visit to another account, morph refresh, dashboard (no account highlighted) and the phone drawer each highlight the right account and open its group.

### Measured

Production mode, demo data (~30 accounts): opening an account right after a sync went from 442 to 158 ms (76 → 45 queries). Opening the next account afterwards went from 190 to 151 ms. The dashboard after a sync is unchanged, because it still rebuilds the sidebar once, but that one rebuild now serves every page.

### Manual test

Tested by hand on a self-hosted instance with real data, where this change has been running daily since 25 Nov 2026. No regressions observed.
