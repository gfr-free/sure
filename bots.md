# IBAN series: CI and bot review check (2026-12-14)

Read-only snapshot of we-promise/sure PRs 3510, 3511, 3512, 3515, 3516, 3518, taken 2026-12-14T19:11Z.

## 1. CI on the current head

| PR | head | checks | skipped | mergeable |
|---|---|---|---|---|
| 3510 | 5f1445350 | skipped=2, success=14 | CodeRabbit, Live evals and transport tests | UNKNOWN / UNKNOWN |
| 3511 | 086511f23 | skipped=2, success=19 | CodeRabbit, Live evals and transport tests | MERGEABLE / CLEAN |
| 3512 | 4873ccf67 | skipped=2, success=19 | CodeRabbit, Live evals and transport tests | MERGEABLE / CLEAN |
| 3515 | d56618a40 | skipped=2, success=19 | CodeRabbit, Live evals and transport tests | MERGEABLE / CLEAN |
| 3516 | 4cfeb36fd | skipped=2, success=12 | Live evals and transport tests, CodeRabbit | MERGEABLE / CLEAN |
| 3518 | 2713290c2 | skipped=2, success=13 | CodeRabbit, Live evals and transport tests | MERGEABLE / CLEAN |

No failed or pending check on any of the six heads. Heads match the expectation (3516 4cfeb36fd, 3518 2713290c2, others unchanged). 3510 mergeability was still being computed by GitHub at snapshot time; its review decision is CHANGES_REQUESTED (old jjmata review).

## 2. Bot reviews and comments since 2026-12-12T00:00Z

None. No review, inline review comment or issue comment from coderabbitai, chatgpt-codex-connector, cubic or any other bot on the six PRs since 2026-12-12T00:00Z. Open (unresolved) review threads on the six PRs: 0.

## 3. Human comments since 2026-12-14T16:00Z

Only our own five replies to stueble (no new comments from others):

- PR 3510, 2026-12-14T16:42:36Z, gfr-free, comment id 7706517831: Thank you for testing the whole series on real data, and for writing it up so clearly. It helps a lot to see the import, export and Enable Banking paths confirmed end to end.
- PR 3511, 2026-12-14T16:42:38Z, gfr-free, comment id 7706518440: Thank you for checking the counterparty links against your bank's online banking. Good to see that the bank's own rows stay without an identifier and that a second account at the same insurer stays separate.
- PR 3515, 2026-12-14T16:42:39Z, gfr-free, comment id 7706519055: Thank you, that is exactly the case this PR is meant for, including the older transactions.
- PR 3516, 2026-12-14T16:42:40Z, gfr-free, comment id 7706519625: Thank you, you read it correctly. This is now fixed in this PR. An IBAN-confirmed candidate now replaces a still-pending suggestion on one of its legs when that suggestion rests on amount and date only. It follows the same rules as the cross-currency displacement from upstream PR 5310: only untouched pending suggestions without fees or notes go, a confirmed transfer is never replaced, and a suggestion that is itself confirmed by the IBAN on both sides stays. Tests cover a later sync of one side, a suggestion whose inflow names a different payer, and the windowed sync run.
- PR 3518, 2026-12-14T16:42:41Z, gfr-free, comment id 7706520252: Thank you for the detailed check, especially that rejected counterparts are not recreated by later syncs.
