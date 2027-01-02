# RCA: PR 4064 held 6 h: an auto-review OK 4 s after a Reddit summary clea...
<!-- Index: RCA: PR 4064 held 6 h: an auto-review OK 4 s after a Reddit summary clea... || #4850 -->

## Symptom
PR 4064 held 6 h: an auto-review OK 4 s after a Reddit summary cleared the ask, so no fix run started while the merge sweep held it

## Timeline
- 10:54:16 UTC router posts the Reddit summary on PR 4064 (#4553).
- 10:54:20 the auto reviewer writes pr-4064-HEAD.ok.
- Next 6 h: route-prs says 'waiting for the auto reviewer' each tick; the merge sweep holds the PR (reddit_hold.wait).

## Cause chain (5 whys)
1. No fix run started: route-prs ask() returned None.
2. approved(x, since) saw an .ok newer than the summary (#2583 rule for send-backs).
3. The OK was meant for code, but ask() treated it as an answer to the summary too.
4. The merge sweep uses reddit_hold.wait, which needs a push or 'Reddit: no change'; the two paths had different rules for one decision.
5. Lesson 3032 unified the writer and gate rules, but not the OK check in ask().

## Why tests missed it
No test ran the real order (summary, then .ok seconds later).

## Why nobody noticed sooner (missing alarm?)
The stuck_pr alarm fires only after hours; nothing compared the two paths' views of one PR.

## Fix
ask() no longer lets an .ok clear an ask whose body is a Reddit summary (REDDIT_BRIEF). Only a push or 'Reddit: no change' does, as in reddit_hold.wait.

## Prevention
tests/test_reddit_hold_ok_race.sh. Follow-up: one shared decision function in reddit_hold for both paths.

## System that prevents it
Enforced by: tests/test_reddit_hold_ok_race.sh
Proof signal: PRs held by Reddit and 'waiting for the auto reviewer' at once: 0
