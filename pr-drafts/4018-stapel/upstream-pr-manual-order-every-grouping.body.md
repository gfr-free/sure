
## Problem

The manual account order (#4341) is stored per account type. When the sidebar's first level is another field from #4018 (institution, owner, currency, custom group, and so on), one group mixes account types, so the sidebar hides the sort button completely. On a phone it looks like the feature is missing. The same gap came up in the test report on #4018: a custom order is most useful inside custom groups.

## What changes

- **Every grouping keeps its own order.** Accounts are ordered per grouping dimension (`preferences["manual_list_order"]["accounts"][dimension]`). The account type grouping keeps using the existing `manual_account_order`, so existing orders stay as they are. Accounts not yet placed in another grouping fall back to their account type order.
- **Groups can be sorted.** In sort mode, first-level groups get a grip, and their order is saved per dimension (`…["groups"][dimension]`). This covers the account type groups, which had a fixed order until now, and the "Not set" group. New groups appear at the end.
- **Subgroups can be sorted.** Second-level subgroups get a grip too. Their order is saved per dimension and per group (`…["subgroups"]["dimension:group_key"]`).
- **Dashboard:** a saved order applies wherever the same grouping is shown, including the dashboard balance sheet.
- This only applies to the manual order ("Manual (drag to reorder)"). The other orders work as before.

### Technical notes

- New endpoint `PATCH /accounts/reorder_groups` (`level`, `dimension`, `group` for subgroups, `keys`); `PATCH /accounts/reorder` takes an optional `dimension`.
- Strict validation: known dimension, known level, a key format per level (`[a-z0-9_]{1,100}`, 12-hex tokens, UUIDs), at most 500 entries and 500 lists per kind. Account ids go through `accessible_accounts`.
- Moving entries keeps the positions of entries that list doesn't show (another tab, another group), the same approach as the existing per-type save.
- Nested lists: the shared `sortable_list_controller.js` runs under three names (`sortable-group-list`, `sortable-subgroup-list`, `sortable-list`), because Stimulus ignores events from a nested controller of the same name. It gets `itemSelector`, an `ownsItem` guard in `dragStart` and `dragEnd`, and mirroring by the controller's own attribute names.
- Shared markup: an `accounts/_sort_handle` partial and the `sidebar_sortable_list_data` / `sidebar_sortable_item_data` helpers replace three hand-copied attribute blocks.
- The sidebar cache key includes the new preference.

## Relation to #5173

#5173 (sidebar settings menu, hiding accounts) also touches the manual order (`keep_sidebar_hidden_positions`). Whichever lands second needs a merge. I'll bring hidden accounts and the in-place order switch to the per-grouping orders here so the two work together.

## Stacking

This PR is based on `stack/account-subgroups`, which is the head of #4018. Please merge #4018 first; GitHub then retargets this PR to `main`.

## Screenshots

Mobile (before: grouped by institution with the manual order, so no sort button; after: sort mode with grips for groups and accounts)

![mobile](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/account-order-groupings/mobile-before-after.png)

Desktop

![desktop](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/account-order-groupings/desktop-before-after.png)

## Validation

- `account_manual_order_test.rb` system tests (group keyboard move, group mouse drop over another group's account list, an account drag that doesn't grab the group, another grouping saving its own account and subgroup order), plus the controller, model and helper tests.
- Rubocop, erb_lint, Biome and Brakeman are clean; CI is green.
