Closes #5944

## Problem

Two follow-ups from the calculator work:

1. **Bounds were checked against the JS number, but the field submits the typed digits.** A plain number is rounded on its own digits when it is submitted, so "0.0049999999999999999999" is sent as 0.00. The bounds check used the JS number (about 0.005), which rounds to 0.01 and passed a minimum of 0.01. On the goal consume form, pressing Enter submitted the form, and the server rejected the amount without a usable error ("Content missing" in the modal).
2. **Parentheses were silently dropped.** The input filter removed "(" and ")", so "2*(3+4)" became "2*3+4" and showed "= 10.00".

## What changes

- `amountBoundViolation` takes the raw text and checks min/max against the amount as it will be submitted (`fixedAmountText`, the same rounding the submit uses). The money field passes its raw value.
- The input filter keeps parentheses. The expression parser does not support them, so "2*(3+4)" stays visible and the field is marked invalid, like any other unsupported expression. Nothing typed is changed behind the user's back.
- Input the field ignores or cannot read now says so. A letter or a second decimal point in one number used to be dropped without any feedback. The result slot next to the amount now shows a short hint in red ("Numbers and + − × ÷ only", "One decimal point per number") for 2.5 seconds or until the next accepted key. While the text cannot be evaluated, it shows "Not a valid amount" (or "Parentheses aren't supported"). The slot is an `aria-live` region, and it reuses the space already reserved for the result, so the field keeps its size. Texts are added for every locale that already has the calculator strings.

## Screenshots

Goal consume form, "0.0049999999999999999999" with minimum 0.01, submitted with Enter before blur:

| Before | After |
|---|---|
| ![before](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/issue-5944/before-goal-enter.png) | ![after](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/issue-5944/after-goal-enter.png) |

New transaction, "2*(3+4)" typed with the calculator open:

| Before | After |
|---|---|
| ![before](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/issue-5944/before-parentheses.png) | ![after](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/issue-5944/after-parentheses.png) |

Hints for a letter, a second decimal point and parentheses, with the calculator closed and open:

![hints, calculator closed](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/issue-5944/hints-closed.png)
![hints, calculator open](https://raw.githubusercontent.com/gfr-free/sure/pr-screenshots/issue-5944/hints-open.png)

Field sizes are unchanged: this PR touches no markup or CSS. Measured in the browser, the amount field on the new transaction form is 518 × 102 px before and after.

## Owner decisions

- Parentheses stay in the field and make it invalid, instead of adding parenthesis support to the parser.
- Fix against main as its own PR, independent of the open money field stack.

## Validation

- New tests: system tests for the three hints (shown, replaced by the next accepted key, fading on their own), JS unit test for bounds on the raw digits (0.0049999999999999999999 against min 0.01, 1.005 against max 1), system test that Enter before blur on the goal consume form is blocked and nothing is recorded, system test that parentheses stay and mark the amount invalid.
- Locally green: JS unit tests (324), goals form and money field calculator system tests (21 runs). RuboCop, erb_lint, Biome and the i18n test clean.
- Full CI green on a copy of the branch, except `scan_ruby`: bundler-audit reports today's websocket-driver advisory (GHSA-pf93-24xc-xgxc), which affects main the same way and is not touched by this PR.
