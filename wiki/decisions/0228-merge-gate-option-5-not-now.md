# 0228: merge gate option 5 and batch train phase 1 not now
<!-- Index: 0228: merge gate option 5 (named gate checks) and batch train phase 1 not now (#1728) || accepted -->
Topics: board-and-github workers

Status: accepted, 2026-12-26 (manager decision, #1601, part of #1728).

## Context
Manager step #1601 asked for a decision on option 5 after a day of slot cycle data. The #1601 card is not readable by workers, so item 4 is quoted from option 5 in wiki/plans/merge-throughput.md, word for word:

> 5. (new) Wait only for named gate checks. Today both the sweep (`pending()`) and the merge gate (tools/self-merge-pr `gate_ci()`) wait for every check on the head, so the slowest workflow sets the slot cycle. A named gate list would shorten it, but it changes the merge gate: a red non-gate check would no longer block a merge. Needs a decision record and data first (which workflows run on PRs, how long each takes). Deferred to after P1's measurement.

The P4 trigger, word for word from the same plan:

> P4 (after a day of P1 data): if median slot cycle is still over 10 min, start batch-train phase 1.

Data since 2026-12-24: slot cycles n 17, median 5 min, p90 8 min, max 14 min. The numbers come from the "slot cycle" lines in claude-work.log; no re-measure is needed.

The merge queue is settled by decision 0157 (merge queue needs an org move).

## Options
- (a) Option 5 now: wait only for named gate checks.
- (b) Batch train phase 1 now.
- (c) Neither now.

## Choice
(c) Neither now.

## Why
- The P4 trigger is not met: the median slot cycle is 5 min, under the 10 min line.
- p90 is 8 min and only the max (14 min) is over 10, in one of 17 cycles. That is not a throughput problem worth a new mechanism.
- Option 5 changes a safety gate: a red non-gate check would no longer block a merge. The gain is small at 5 min, so the risk is not paid for.
- Batch train phase 1 adds a new moving part for a problem the data does not show.
- The merge queue is not an alternative: see decision 0157.

## Revisit
When a day of slot cycle data has a median over 10 min, the manager writes a new record that supersedes this one.
