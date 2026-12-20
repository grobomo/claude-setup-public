# 0137: Single merger while a batch is in flight
<!-- Index: 0137 Single merger while a batch is in flight (#1590) -->

Topics: workers general
Status: accepted (2026-12-19, card #1590)

## Context

The batch train (#1463, #1496) landed 0 PRs in a day (#1590): about 65 builds, 20 "batch: CI green", 0 "merged in train order", 21 "refused". `hand-merge-pr --batch` refuses when main is not the token's base (`batch_refusal`), and the serial path merged about 8 PRs an hour, so main always moved during the batch CI. The #1549 hold only held serial PRs sharing a file with the batch, after 3 rebuilds. The two rules disagreed: a disjoint serial merge was allowed but still made the batch refuse.

## Options

1. (a) While a batch is in flight (build until outcome) hold every serial merge (exit 3 "batch in flight").
2. (b) `batch_refusal` accepts a moved main when the new commits share no file with the batch.

## Choice

Option (a), reusing the PRIORITY file of #1549 with the file list `["*"]` (hold everything outside the batch). The sweep writes it at each successful build, clears it when the batch lands, fails, or has no queue left; the 45 min MAX_AGE still frees a stuck hold. The #1549 "3 rebuilds" counter is removed: it is dead code once the hold starts at the first build.

## Why

- Batch CI time: the card puts a CI run at 7-20 min, under the 20 min rule of the card, so a hold costs the serial path at most one CI run per batch. (This worker could not read the router log, so the time is the card's, not measured here.)
- (b) is not enough alone: a disjoint move still changes main's tree, so the token's tree check after each merge (`batch_tree_check`) would fail and stop all batch merges (STOP). Making (b) safe means rebuilding or re-testing, which is the loop we are leaving.
- Matches the community advice in the card: one merger, the train is the only path to main (Reddit, via the card).
- Costs nothing new: `hand-merge-pr` and the sweep already call `merge_priority.waits_for` before the lock; a batch member and `--batch` merges are never held.

Residual risk: a batch whose CI runs over 45 min loses the hold and may be rebuilt; the old behaviour returns, no deadlock. The second refusal cause (PR 1069 refused while main == base) is not found yet: the sweep now logs the refusal reason from `hand-merge-pr` (`ctx.last_err`), so the next one names itself.
