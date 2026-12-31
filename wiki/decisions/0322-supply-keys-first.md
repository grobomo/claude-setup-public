# 0322: supply keys go second in the P0 step picker
<!-- Index: 0322 supply keys first || #4578, extends 0310 option (c) -->
Topics: workers

Status: proposed

## Context
Decision 0310 rejected option (c) (planner, router or claim-gate keys first) as the main fix, because it moves which keys go, not how many. Supply stayed below inflow and the fix was (a). A different problem is left: a delegate that fixes the planner, the split, the filer or the claim gate waits in feed order behind older plain keys, so the cause of the slow supply is fixed last (#4578, part of #1728).

## Options
- (a) Keep feed order (#3868 only sorts user keys). Simple; supply fixes wait.
- (b) Three stable bands in pick(): user keys, supply keys, the rest. A supply key has the tag `p0-support:` or names start-planner-run, p0_step.py, route-cards-to-workers, route-start or check-claims in the title or fact of its delegate rows. No new feed field.
- (c) A new `priority: supply` field set by collect-planner-feeds. Cleaner, but that file is changed by open #4570.

## Choice
(b). Same count of keys moves, so 0310's point stands: this fixes order, not rate. A user key still goes first. Retire and hold rules are unchanged. The text match is loose (a plain key that mentions route-start jumps ahead): the cost is one early pick, no loss.

Unknown from the card: start-planner-run has its own fast path (0310 (a)); it does not call pick(), so it keeps its order. Not changed here.

## Undo
Revert the PR; feed order returns.
