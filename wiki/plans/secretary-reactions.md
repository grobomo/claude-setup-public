# Plan: secretary queues the user's reactions (#105)
<!-- Index: Secretary: queue the user's stop-reactions (#105) -->

Status: done 2026-12-11 (#105): collect_reactions in tools/secretary, tests/test_secretary_reactions.sh; meanings recalibrated 2026-12-11. Live check waits on a real user reaction.

## Problem
`collect` reads `issues/comments?since=T`. A reaction does not
change a comment's `updated_at` (checked 2026-12-09: reaction at
21:33Z, comment updated_at stayed 21:27Z), so reactions are never
seen. GitHub has no "reactions since" endpoint.

## Approach
Per repo, per collect (every 2 min):
1. One call: `issues/comments?sort=created&direction=desc&per_page=50`.
   Each comment carries a `reactions` rollup (counts per emoji).
2. Only `[claude]` comments count. Compare the rollup with the
   stored one.
3. Changed: fetch `issues/comments/ID/reactions`, keep the repo
   owner's new reactions only.
4. First run per repo: store counts, queue nothing (baseline,
   same rule as comments).
Cost: +1 REST call per repo per collect (3 repos: 90/h of 5000/h),
plus one per changed comment.

## What gets queued
- `-1` (thumbs down), `confused`: P1 item "stop and rethink"
  (gh_key `reaction:<id>`, so each reaction queues once).
- `+1` (thumbs up): P3 item "yes / approved / go ahead"
  (user asked on #105, 2026-12-09). Low priority, so it never
  jumps ahead of real comments.
- Others (`heart`, `hooray`, ...): not queued. Each would cost a
  turn for no instruction.
Removing a reaction: ignored.
Storage: rollup per comment in `meta` (`rx:<comment id>`), baseline
marker `rxbase:<repo>`. No new table.

## Out of scope (now)
Reactions on issue bodies (Claude rarely writes issue bodies the
user answers). Revisit if needed.

## Tests (fake-gh, like the comms-app tests)
- baseline run queues nothing
- new -1 on a [claude] comment -> one P1 item
- +1 -> nothing; same -1 seen twice -> one item
- reaction on a user comment -> nothing
- reaction by someone else -> nothing

## Update 2026-12-11: meanings recalibrated (#105)
The user's own meanings replace the ones above (code:
`REACTIONS` in tools/secretary, tests 6c, 7a-7c):
- +1: good work, go ahead with the plan (P3).
- -1: I disagree, re-evaluate (P1).
- confused (sad face): disappointed; reply with what went
  wrong and what I will change (P1).
- eyes: watching; post a short update at each step.
- laugh, hooray, heart, rocket: happy / celebrate / love /
  exciting. No action, no reply. Rocket is no longer a
  go-ahead.
