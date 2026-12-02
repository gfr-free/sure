Related to #1948

### Problem

1. `Transaction::Search#transactions_scope` already joins `entries`. `TransactionsController#index` and `MerchantsController#show` then ordered with `Transaction.reverse_chronological`, which joins `entries` a second time. The page count (`SELECT COUNT(*) FROM transactions …`) therefore ran with two joins on `entries`.
2. `Family#entries_version`, `#entries_cache_version`, `#categories_version` and `#recurring_transactions_version` each read `count` and `maximum(:updated_at)` with two separate queries. The transactions index computes several of them per request.

### Change

1. Both controllers order with `merge(Entry.reverse_chronological)`, which reuses the existing join. Same ordering, same rows.
2. Each version reads `count(*)` and `max(updated_at)` with one `pick`. The version strings are identical to before.

### Tests

- The transactions index's page count joins `entries` exactly once.
- The entry and category versions keep their exact format and read each table once (4 queries for both entry versions together).

### Measured

Production mode, demo data (~8,700 transactions): transactions list 218 → 180 ms, page 2 193 → 170 ms, search 201 → 178 ms, 3 queries fewer per request. With a 10× copy of the demo data (81k transactions) the warm index went from 295 to 247 ms.

### Manual test

Tested by hand on a self-hosted instance with real data, where this change has been running daily since 25 Nov 2026. No regressions observed.
