> **Stacked PR.** Base is `stack/transfer-form-keeps-entries` (= head of #5850, which sits on #5833). Review #5833 and #5850 first; once they land, this PR can be retargeted to `main` and shows only its own part. Overlaps #5938 (calculator button) in four files: the money field controller and partial, the amount helpers and their JS tests. Both PRs round with the same `formatFixedAmount`; whichever lands second is rebased onto the other, keeping one rounding helper and the operator row from #5938.

## Problem

#5833 moved every amount field to the shared money field. The remaining decimal fields are still browser number inputs: trade and conversion quantities, loan interest and insurance rates, credit card APR, loan rate changes, and decimal settings (classifier values, categorization thresholds). In Chromium a number input drops a comma decimal, so "1,5" is sent as 15.

## What changes

- **`decimal_field` form builder helper.** Built on the money field, without a currency: it reads comma and dot decimals, keeps the field's own precision and min/max, and supports the money field's expressions. Used for quantities, rates, rate changes and decimal settings.
- **Saved amounts** are shown with the field's decimal separator (`12,50` instead of `12.5` for comma currencies).
- On a disabled field (for example a fixed-rate loan) the operator buttons are disabled too.
- **Guard test.** `test/architecture/no_number_inputs_test.rb` fails when a decimal input is built as `number_field` / `type="number"` or as a hand-built `inputmode="decimal"` text input. Whole-number inputs (years, months, counts, timeouts) are allowed. The rule is documented in the design system guide and AGENTS.md.

## Effects on other parts of the app

- Integer fields stay number inputs: year built, mileage, area, term and target months, recurrence counts, rows to skip, AI settings and timeouts. A comma decimal would be wrong there.
- Submitted values are normalized to a dot decimal as before, so controllers and models are unchanged.
- Rounding to a field's precision now works on the decimal digits, halves away from zero, for plain numbers and expressions alike (`1.005` and `1.005*1` both become 1.01 on a 2-decimal field; before, `toFixed` gave 1.00 for the expression). The bound check, the goal form, the split and exchange-rate readers and the cost basis total use the same rounding, so what they predict matches what is sent.

## Owner decisions

- Build on #5850 so the decimal fields share the money field's parsing, paste handling and raw value option.
- Keep #5833, #5850 and #5938 as separate PRs; no calculator code in this one.
- Integer fields keep the plain number input.

## Validation

- New and updated tests: `styled_form_builder_test`, `no_number_inputs_test`, `loans_controller_test` (disabled operators on fixed-rate rows), `properties_controller_test`, `recurring_transactions_controller_test`, `settings/classifiers_controller_test`, system tests for loan rate changes, holding cost basis and trades, JS unit tests for the amount helpers.
- Locally green: JS unit tests (322), architecture, helper and the affected controller tests (701 runs), the affected system tests (31 runs). RuboCop, erb_lint and Biome clean. The full suite runs in CI.
- Tested by hand in a test deployment.
