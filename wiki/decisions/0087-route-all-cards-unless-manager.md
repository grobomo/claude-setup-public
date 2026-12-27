# 0087: Every Queued card goes to workers unless labeled manager (#830, from #818)
<!-- Index: 0087: every Queued card goes to workers unless labeled manager (#830) || proposed -->

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/route-start:1106); was proposed.

## Context
The router only routed cards with the `worker-ok` label. Cards without it sat in Queued while workers were idle (#823). The user (#818): make every card worker-ok; keep a separate set for manager-only cards.

## Options
1. Keep opt-in (`worker-ok`) and label more cards by hand. Fails: every new card waits on the manager, the bottleneck #818 asks to remove.
2. Opt-out: route every Queued card unless it carries a `manager` label (or a blocked flag).
3. Route everything, no exceptions. Fails: some cards need the manager's rights (gsu plans, merges, secrets).

## Choice
Option 2. `worker-ok` stays readable for old cards but is no longer required.

## Why
- Matches the user's words in #818 and the priority "keep every worker busy".
- The exception is explicit and visible on the card (`manager` label), so a stranger can tell why a card is not routed.
- Blocked cards and Waiting/Pending columns stay out, as before.

## Undo
Revert the router change; cards fall back to needing `worker-ok`.

## Limits
A worker may get a card it cannot finish (needs root or a secret). It flags it up (worker autonomy, #275); the manager then adds `manager`.
