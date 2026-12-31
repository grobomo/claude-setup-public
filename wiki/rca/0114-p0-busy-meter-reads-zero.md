# RCA: the P0-busy meter printed p0 0% for real P0 work when no test-only ...
<!-- Index: RCA: the P0-busy meter printed p0 0% for real P0 work when no test-only ... || #4508 -->

## Symptom
the P0-busy meter printed p0 0% for real P0 work when no test-only label command was set

## Timeline
#4453 added the P0-busy meter (tools/measure-worker-busy). Its label lookup ran only when MEASURE_LABELS_CMD was set, and only the test set it. Found by planner draft dl-3b0a0531, card #4508 (part of #1728).

## Cause chain (5 whys)
1. The meter showed p0 0% beside a busy fleet. Why: p0_cards found no card with label p0-of-P0, so only the active P0 card itself counted.
2. Why: with MEASURE_LABELS_CMD unset it skipped every label lookup (`if not cmd: continue`).
3. Why was it unset: no caller (show-session-facts, post-daily-briefing) sets it; the variable existed only so the test could fake labels.
4. Why did tests pass: the test always set the variable, so the default path had no test.
5. Why: a test hook was the only label source, so the production path was a silent no-op.

## Why tests missed it
tests/test_measure_worker_busy.sh set MEASURE_LABELS_CMD in its only P0 case. The default path was never run.

## Why nobody noticed sooner (missing alarm?)
0% is a plausible number, and an unreadable lookup printed it too (the lookup failure counted as not P0). Nothing showed the difference between zero and unknown.

## Fix
#4508: with MEASURE_LABELS_CMD unset, p0_cards reads the board's saved cards copy once per run (BOARD_CARDS_CACHE, else cards-v2.json in the gh_limit state dir) and takes each route-N card's labels from it; gh only for a card the copy lacks. No readable copy (or no gh answer): p0 ? in text, null in --json. fleet-busy-fact already skips non-int p0busy; post-daily-briefing reads only busy. Pinned by tests/test_measure_worker_busy.sh with the variable unset; a mutant without the copy lookup fails it.

## Prevention
- Done: default lookup, ? for unknown, tests for both.
- A test-only env hook must not be the only source of a production value: test the path with the hook unset.
