> **Stacked PR.** Base is `stack/transfer-form-keeps-entries` (= head of #5850, which sits on #5833). It also contains the calculator button from #5938, so the diff shows #5938's changes until that PR is merged. Review #5833, #5850 and #5938 first; after they land this PR shrinks to its own part.

## Problem

#5833 moved every amount field to the shared money field, and #5938 gives the money field a calculator button. The remaining decimal fields are still browser number inputs: trade and conversion quantities and prices, loan interest and insurance rates, credit card APR, loan rate changes, and decimal settings (classifier values, categorization thresholds). In Chromium a number input drops a comma decimal, so "1,5" is sent as 15, and these fields have no calculator.

## What changes

- **`decimal_field` form builder helper.** Built on the money field, without a currency: it reads comma and dot decimals, keeps the field's own precision and min/max, and shows saved values with the field's decimal separator. Used for quantities, prices, rates, rate changes and decimal settings.
- **Calculator everywhere.** These fields get the calculator button, live result and "=" from #5938. The old row that opened on focus is gone. On a disabled field (for example a fixed-rate loan) the button and operator buttons are disabled too.
- **Saved amounts** in money fields are shown with the field's decimal separator (`12,50` instead of `12.5` for comma currencies).
- **Guard test.** `test/architecture/no_number_inputs_test.rb` fails when a decimal input is built as `number_field` / `type="number"` or as a hand-built text input. Whole-number inputs (years, months, counts, timeouts) are allowed. The rule is documented in the design system guide and AGENTS.md.

## Effects on other parts of the app

- Integer fields stay number inputs: year built, mileage, area, term and target months, recurrence counts, rows to skip, AI settings and timeouts. Calculating makes little sense there, and a comma decimal would be wrong.
- No change to how amounts are validated or stored. Submitted values are normalized to a dot decimal as before, so controllers and models are unchanged.

## Owner decisions

- Build on #5850 so the decimal fields share the money field's parsing, paste handling and raw value option.
- Calculator on every decimal field, not only on amounts. Integer fields keep the plain number input.
- Keep #5833 and #5850 as separate PRs.

## Validation

- New and updated tests: `styled_form_builder_test`, `no_number_inputs_test`, `loans_controller_test` (disabled calculator on fixed-rate rows), `properties_controller_test`, `recurring_transactions_controller_test`, `settings/classifiers_controller_test`, system tests for loan rate changes, holding cost basis, trades, money field calculator and operators, JS unit tests for the amount helpers.
- Locally green: JS unit tests (259), architecture, helper and the affected controller tests, money field system tests (46 runs). RuboCop, erb_lint and Biome clean on the changed files. The full suite runs in CI.
- Tested by hand in a test deployment together with #5938.
