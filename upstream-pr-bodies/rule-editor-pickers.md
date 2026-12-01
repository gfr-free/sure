## Problem

In the rule editor, choosing a category or a merchant looks and works differently from the transaction form. The conditions "Transaction category" and "Transaction merchant" and the actions "Set transaction category" and "Set transaction merchant" use plain native selects: no search, no category icons or colours, no merchant logos, and subcategories look like top-level categories. With many merchants the list is hard to use.

Closes #12

## Change

Those four values now use the same pickers as the transaction form, `DS::CategorySelect` and `DS::MerchantSelect`, with search, icons, indented subcategories and inline "Create …".

- `Rule::ActionExecutor` and `Rule::ConditionFilter` get `picker` (`:category`, `:merchant` or nil) and `picker_records`. `as_json` includes `picker`, so the Stimulus controllers know which picker to show when the type changes. `options` is unchanged and stays the label lookup for rule summaries.
- Pickers for saved values are rendered by the server in their row. Blank pickers for type changes and new rows are rendered once per form (`rule/_value_picker_templates`, one per side and kind, because conditions list `available_merchants_for` and actions `assignable_merchants_for`). A row clones one and renames the field on the cloned nodes (`utils/rule_value_picker.js`); no HTML is re-parsed.
- A category or merchant created in one picker is added to the other pickers and templates on the form (the pickers dispatch `category-select:created` / `merchant-select:created`).
- Switching a condition to "is empty" swaps its picker for a blank one, so it never shows a choice it does not post.
- `DS::CategorySelect` takes `attribute:` (default `:category_id`) and `label:` (`false` hides it); the trigger id is unique per field for other attributes. `DS::MerchantSelect` takes `prompt:` (placeholder without a blank option) and `selected_label:` for a saved id it does not list (for example a merchant on accounts the user can't see), which shows "Unavailable" or the existing label instead of an empty picker.
- `Rule::Action` validates presence of the value for category and merchant actions set by a user: the pickers start empty, while the native select always had its first option chosen. An older action saved blank stays valid until its type changes.

The split action rows are not part of this PR.

## Screenshots

Before, native selects expanded for the screenshot:

![before merchant](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/rule-value-pickers/vorher/2-native-selects.png)
![before category](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/rule-value-pickers/vorher/3-native-category.png)

After, category search in the action and merchant search in the condition:

![after category](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/rule-value-pickers/nachher/2-category-search.png)
![after merchant](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/rule-value-pickers/nachher/3-merchant-search.png)
![after form](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/rule-value-pickers/nachher/1-edit.png)

## Owner decisions

- The rule editor uses exactly the transaction form's pickers, including search, icons and the subcategory tree.
- Creating a new category or merchant directly from the rule editor is allowed, like in the transaction form. Locked categories stay locked.

## Impact

None on balances, reports, syncs or jobs. Stored values, rule execution, rule summaries, the API, assistant/MCP rule tools and imports/exports are unchanged; they work with ids. The new presence validation only rejects a category or merchant action without a value when a user saves it, a state the old form could not submit.

## Validation

- Tests: `test/models/rule/action_test.rb`, `test/components/DS/rule_value_pickers_test.rb`, `test/controllers/rules_controller_test.rb`, `test/system/rules_test.rb` (pick category and merchant via search, switch condition types back and forth, a category created in one picker can be picked in another, "is empty" resets the picker).
- Rule models, rules controller, DS components and the rules system tests pass on current main; full CI on the branch.
- `bin/rubocop`, `erb_lint`, `npm run lint`, `bin/brakeman`: clean.
