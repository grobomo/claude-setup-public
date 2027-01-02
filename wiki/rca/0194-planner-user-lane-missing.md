# RCA: a user-priority delegate key waited 4.5 days for a card (#4797)
<!-- Index: RCA: user-priority delegate key had no card for 4.5 days || #4797, part of #1728 -->
Topics: workers wiki-and-docs
Prevents: dl-88eafcdb

Found: 2027-01-01 by the manager, from the 03:53 CST planner tick. Part of #1728. Numbers below come from the card text; a worker has no access to the live planner state, so they are not re-checked here. The code line numbers are read from main at the time of writing.

## Symptom
The 03:53 CST tick said "starved: 6 startable, 0 standby + 5 spare, 5 workers + 2 = 7 needed", so NEED = 1, and the draft filed 2 assign-of-1199 items. Three user-priority keys had no card: dl-df3660a2 and dl-c5e9d333 (filed 01:23 CST), dl-871eebec (03:25 CST). The plan key dl-88eafcdb (2026-12-28 15:35 CST) had no card for 4.5 days. 522 delegate keys were open; the oldest 7803 min.

## Timeline
- 2026-12-28 15:35 CST: dl-88eafcdb filed. Step 1 of its plan (tools/delegate --priority user, #3868) shipped alone.
- 2027-01-01 01:23 and 03:25 CST: three more user keys filed, none got a card.
- 2027-01-01 03:53 CST: the tick above; at 04:10 CST `p0_step.py uncarded` printed 0.
- The manager re-filed dl-d8c218c7 as dl-871eebec: the new key went to the back of the same queue.

## Cause chain (5 whys)
1. A user key reaches a worker by two paths and both were closed. Path A, the planner tick, files only NEED = floor - supply cards, usually 1 or 2. Path B, modules/runner/p0_step.py, hands user keys out first but only to standby workers, and there were 0.
2. In path A the full-spec rows were picked oldest first (spec_items) and priority was never read there. Its only use was the feed cut (cut_delegate_rows): user rows are cut last, but do not move up.
3. The draft model was not told about priority: modules/runner/planner-brief.md had no priority rule.
4. Step 1 of the 12-28 plan shipped alone. The lane never got a card because of whys 1 and 2.
5. Nothing caught it: the #4447 counter was dead. (a) The feed rows of user keys carried "t": null, so the age test in cardless_user_keys never passed; (b) the age limit P0_STEP_USER_AGE_H defaulted to 12 h; (c) modules/claude/daily-reflection/score-manager.py read planner-feed.jsonl, a file that does not exist, so the scorecard line always said "no data".

## Why tests missed it
The #4447 test (tests/runner/test_p0_step_user_key_card.py) built its feed rows by hand with a "t"; no test built them through collect-planner-feeds, so the missing "t" never showed. The score-manager test set P0_STEP_FEED, so the path lookup was never run. No test ran a tick at the floor with a user key waiting.

## Why nobody noticed sooner (missing alarm?)
The alarm existed (scorecard line, #4447) and was silent: "no data" is not a failure. Session facts showed nothing about a user key with no card.

## Fix
- collect-planner-feeds: a delegate row carries "t" from delegate.jsonl.
- p0_step.py: P0_STEP_USER_AGE_H default 1. score-manager.py: finds the feed through planner-feed.path.
- start-planner-run: spec_items lists user rows first, oldest first. New user lane: an open user-priority key with no card and no standby worker to take it is filed even at or above the floor, at most 3 per tick, apart from NEED. A full-spec row is posted as is; other rows go to a small draft whose feed holds only those rows and the open card titles.
- planner-brief.md: user-priority rows come first and are never dropped for assign-of items.
- Session facts: "user key no card: KEY N min" after 60 min (modules/claude/continuous-work/user-key-facts.py).
- Tests: tests/runner/test_planner_user_lane.py, test_user_key_facts.py, test_collect_planner_feeds.py, test_score_manager.sh.

## Prevention
- Done: the items above.
- After the merge: `p0_step.py uncarded` on the live feed prints the true count, and a live tick files one of the three keys (the PR body links the tick row).

## System that prevents it
Enforced by: modules/runner/start-planner-run (user lane) and tests/runner/test_planner_user_lane.py
Proof signal: session-facts lines "user key no card" and the scorecard line "user keys older than 1 h with no card": 0
Check: manual no command measures this signal yet, a person reads it
