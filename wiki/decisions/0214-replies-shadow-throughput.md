# 0214 Replies shadow: draft more per tick, wait longer, oldest first (#3006)
<!-- Index: 0214 Replies shadow throughput || accepted-by-worker, pending manager review -->
Topics: workers testing

Status: superseded by [0223](0223-replies-shadow-sample.md) (#3402 backlog sweep; in part where the newer record says so); was proposed 2026-12-25. Part of #1728. Does not change [decision 0206](0206-phase5-agreement-bars.md): its bars and its floor of 20 compared items or 24 h stay, and so does the counting (every compared item is a row).

## Context
One draft per 5-min tick (newest first) means most items turn `missing` at 30 min, and the 90% bar fails on `missing`. Detail and options: [the plan](../plans/replies-shadow-throughput.md).

## Options
- (a) Fixed sample of items. Changes the counting: would supersede 0206.
- (b) 2 drafts per tick (`PHASE5_DRAFT_MAX=2`).
- (c) Missing window 2 h instead of 30 min.
- (d) Oldest first, among items the manager acted on.

## Choice
(b) + (c) + (d). Sampling (a) only if `missing` is still over 10% after 3 days; that needs its own record that supersedes 0206's counting.

## Why
(b) is config only and fits the unit's 900 s limit; (c) and (d) cost nothing and fix the burst starvation that more drafts alone leave. All three keep 0206's counting, so no gate and no accepted record changes. The cost is at most 2x drafts (each capped at the role budget); the real cost per draft is unmeasured, so step 1 of the plan measures it first. Sampling is not first because it needs a counting change and makes the floor last longer at low volume.

## Limits
More drafts change the class mix, not the number of rows (a missed item is already a `missing` row), so the 20-item arm of the floor is untouched. The 24 h verdict moves up to 2 h later only if the 24 h arm binds. B waits for step 1: why #2751 lowered DRAFT_MAX, the RAM-skip count, and the real cost per draft.

## Not decided here
No code or env change is made by this record. The env step is a deploy and needs the manager's tap.

Sources: #3006, #1728, decision 0206, wiki/plans/replies-shadow-throughput.md, lesson 2691.
