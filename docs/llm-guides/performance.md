# Page performance

Most slow pages in Sure come from a few repeated mistakes. Use the patterns below
for new pages and when changing existing ones.

## Every page is checked for N+1 queries

`test/integration/page_n_plus_one_test.rb` opens each page of the web app once,
after giving the family at least three rows in each list, and fails when the
same SQL statement runs more than twice from the same line of code.

- **New page:** add its `controller#action` and path to `PAGES`. The test fails
  for any GET route that is neither in `PAGES` nor matched by `EXCLUDED`.
  Exclude a route only when it is not a page of family data (API, downloads,
  sign-in flows, provider setup) and give the reason.
- **New list on a page:** make sure `seed_lists` creates at least three rows of
  it, or an N+1 over that list stays hidden.
- **The test reports a repeat:** preload the association (`includes`,
  `preload`) or load the data once for the whole list and look it up in memory.
  Add an entry to `ALLOWED_REPEATS` only for a repeat that does not grow with
  the data, such as one query per chart or per period, and say why. Entries
  starting with `known:` are N+1s still to fix; the test fails once one stops
  repeating, so remove the entry with the fix.

## Patterns

- **Load once per request.** Read the accounts the user may see from
  `Current.accessible_accounts` instead of calling
  `Current.user.accessible_accounts` again in each helper or partial. A loaded
  relation filtered in Ruby costs no further query; `pluck` on it reads the
  loaded rows. `test/architecture/accessible_accounts_usage_test.rb` flags
  ids, lists and membership checks read from `Current.user.accessible_accounts`.
- **Preload rows' associations.** A partial rendered per row must not query; the
  controller or query object preloads what the row shows. Methods a row calls
  (counts, lists of linked accounts) read a loaded association in memory
  instead of building a new query. For account pickers, use
  `Account.with_logo_sources`.
- **Latest sync from the preloaded map.** Read a provider item's latest sync
  with `latest_sync_record`, which the accounts page fills for every item in
  one query, not with `syncs.ordered.first`.
- **Load content when it opens.** A popover, tab or drawer that is closed when
  the page loads goes in a lazy `turbo_frame_tag` with its own route (see the
  transactions filter menu), so the page does not build it on every view.
- **Version caches in one query.** For a cache key that changes when a set of
  records changes, use `relation.data_version` (one `COUNT(*)`/`MAX(updated_at)`
  query) rather than separate `count` and `maximum(:updated_at)` calls. Avoid
  `relation.cache_version` on associations: it is memoized on the relation, so
  a reused association keeps its old version after a change.
- **One cache entry for shared content.** Keep request details such as the
  current path out of the key of a fragment every page renders; mark the active
  item in the browser instead, as the account sidebar does.

## Measuring

Measure with realistic data before and after a change: load the demo data
(`bin/rails demo_data:default`), run `VACUUM ANALYZE`, and time the page in
production mode. Report the median of several warm requests and the number of
SQL queries, and measure the first request after a sync separately, since that
is when caches are rebuilt.
