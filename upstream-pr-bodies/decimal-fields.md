> **Stacked PR.** Base is `stack/transfer-form-keeps-entries` (= head of #5850, which sits on #5833). Review #5833 and #5850 first; once they land, this PR can be retargeted to `main` and shows only its own part. Independent of #5938: these fields use the shared money field, so they get the calculator button from #5938 automatically once that is merged.

## Problem

#5833 moved every amount field to the shared money field. The remaining decimal fields are still browser number inputs: trade and conversion quantities and prices, loan interest and insurance rates, credit card APR, loan rate changes, and decimal settings (classifier values, categorization thresholds). In Chromium a number input drops a comma decimal, so "1,5" is sent as 15.

## What changes

- **`decimal_field` form builder helper.** Built on the money field, without a currency: it reads comma and dot decimals, keeps the field's own precision and min/max, and supports the money field's expressions. Used for quantities, prices, rates, rate changes and decimal settings.
- **Saved amounts** are shown with the field's decimal separator (`12,50` instead of `12.5` for comma currencies).
- On a disabled field (for example a fixed-rate loan) the operator buttons are disabled too.
- **Guard test.** `test/architecture/no_number_inputs_test.rb` fails when a decimal input is built as `number_field` / `type="number"` or as a hand-built text input. Whole-number inputs (years, months, counts, timeouts) are allowed. The rule is documented in the design system guide and AGENTS.md.

## Effects on other parts of the app

- Integer fields stay number inputs: year built, mileage, area, term and target months, recurrence counts, rows to skip, AI settings and timeouts. A comma decimal would be wrong there.
- No change to how values are validated or stored. Submitted values are normalized to a dot decimal as before, so controllers and models are unchanged.

## Owner decisions

- Build on #5850 so the decimal fields share the money field's parsing, paste handling and raw value option.
- Keep #5833, #5850 and #5938 as separate PRs; no calculator code in this one.
- Integer fields keep the plain number input.

## Validation

- New and updated tests: `styled_form_builder_test`, `no_number_inputs_test`, `loans_controller_test` (disabled operators on fixed-rate rows), `properties_controller_test`, `recurring_transactions_controller_test`, `settings/classifiers_controller_test`, system tests for loan rate changes, holding cost basis and trades, JS unit tests for the amount helpers.
- Locally green: JS unit tests (252), architecture, helper and the affected controller tests (701 runs), the affected system tests (31 runs). RuboCop, erb_lint and Biome clean. The full suite runs in CI.
- Tested by hand in a test deployment.
