### Problem

Saving or editing an entry starts an account sync with a window from that entry's date. The post-sync step `Account::Syncer#perform_post_sync` still ran `auto_match_transfers!` over the account's whole history. On an account with a few thousand transactions this was the largest part of the sync after a save.

Separately, `sync_later` folds a new request into an existing recent sync and widens its window, but `expand_window_if_needed` only works on a pending sync. A request that arrived while the sync was already running, dated before its window, was silently dropped. Its balances and transfers waited for the next full sync.

### Change

- `Sync#perform_post_sync` passes itself to `syncable.perform_post_sync`. `Account::Syncer` hands the window start to `auto_match_transfers!(on_or_after:)`. Other syncables ignore the argument.
- `transfer_match_candidates(on_or_after:)` keeps only pairs with at least one leg on or after that date. Both legs may lie up to the match date window before it, so a pair whose new leg is inside the window still matches an older counterpart. Without `on_or_after`, a full sync, matching covers the whole history as before.
- `sync_later`: when the found sync is already running and the request reaches outside its window, the running sync is marked `full_resync_requested`. This reuses the existing follow-up mechanism (`queue_full_resync`) that loan changes already use. If the running sync is being finalized at that moment (`FOR UPDATE SKIP LOCKED` finds its row locked), the request gets its own new sync instead.

### Tests

- Matching from a date skips older pairs, matches a pair that reaches back by the date window, and leaves a pair with no leg on or after the date to a full match.
- `on_or_after` also narrows candidates for given transaction ids.
- The post-sync step passes the sync's window start, and a finished sync hands it on.
- A request before a running sync's window marks it for a full sync, a request inside the window does not, a full request does, and a request beyond a long-running (no longer visible) sync's window gets its own sync.

### Measured

Production mode, demo data: the account sync after saving a transaction went from 220 to 150 ms. The refresh after the save arrives correspondingly earlier.

### Manual test

Tested by hand on a self-hosted instance with real data, where this change has been running daily since 25 Nov 2026. No regressions observed.

### Relation to #4209

#4209 (serialize syncs per syncable) changes the same lookup in `sync_later`. The two are compatible. Keep #4209's `joinable` lookup and add this PR's single line right after it. With both applied, a request beyond a running sync's window joins the sync waiting behind it (which then widens its own window) instead of marking the running one. I tested the combination: sync, sync job, family syncer and transfer matching tests all pass. Whichever lands second, I will do the merge.
