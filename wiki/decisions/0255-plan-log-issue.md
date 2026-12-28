# 0255: Planner Plans go on one plan-log issue per P0 card (#3684)
<!-- Index: 0255 Planner Plans post on a plan-log issue per P0 card, not on the P0 -->
Topics: workers

Status: accepted (manager decides, decision 0069; card #3684, part of #1728)

Supersedes: the posting place in 0184 (Plans were posted on the P0 card #1728 itself). The live path (tools/secretary say) stays.

## Context
Every planner draft was a comment on the P0 card, so the P0 thread filled with Plans and the user's view of the P0 got long.

## Options
- (a) Keep posting on the P0.
- (b) One plan-log issue per P0 card; the P0 gets one comment "Plan log: #M" pointing at it.
- (c) A new issue per Plan: many issues, no single place to read.

## Choice
(b). modules/runner/post-plan-to-log-issue takes the same argv as `secretary say` and is set as PLANNER_POST_CMD in modules/clock/user-jobs-fast.d/planner-run. The P0 -> issue map is STATE_DIR/plan-log.json (0600, temp file + rename).

## Why
- One drop-in command: start-planner-run does not change.
- A lost or broken map only costs a new log issue, never a lost Plan.
- A failed issue create posts nothing (exit 1), so no Plan lands on the P0 by accident.

Community check: none, an internal posting-place choice (rule 7: no outside option to compare).
