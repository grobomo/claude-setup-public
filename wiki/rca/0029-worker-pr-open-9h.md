# 0029: worker PR 674 open 9.6 h (limit 4 h); no scorecard bug
<!-- Index: RCA 0029: worker PR open 9.6 h, scorecard limit 4 h (#1063) -->

Found: 2026-12-17, card #1063 (reflection scorecard, #325).
Fix: analysis in #1063; A done #1065 (0096); B done #1067 (OLD PR alarm, escalated per 0107); C open #694; D not done.

## Symptom
The daily scorecard said: oldest open worker PR #674 waits 9.6 h;
limit 4. The scorecard is right: `oldest_pr()` in
`modules/claude/daily-reflection/score-manager.py` takes
`now - createdAt` of the oldest open PR on a `claudeN/` branch.
Nothing is wrong with the timer or the limit.

## What the PR history shows (PR comments)
1. A comms-app UI change (floating Approve bar, card #844) was
   opened at 01:28 UTC. Its first CI run was red at 01:38.
2. Over the next 8 h it got about 12 fix rounds. Each round: a
   manager review, a worker fix run (25-50 min), then a CI
   round trip (7-20 min) that came back red on a different
   browser check (#208, #384, #446, #175, #956, #usage tap).
3. No worker has a browser (#694), so none of these checks could
   run before the push. CI was the only test, one failure per
   round.
4. The router's cap (MAX_FIXES=2) did not stop it: a newer
   "changes" review is always one more run (#374, #547), with no
   upper bound. The STUCK PR alarm (#684) fires at the cap, but
   the PR kept getting extra runs, so it never became "taken over".
5. At 09:07 the manager asked for one more run (rebase after a
   main conflict plus the 415 px check). No worker comment or
   commit followed in the 2 h to 11:20. The reason (worker busy,
   usage limit, P0 hold) is in the router state and journal, not
   in the repo, so it cannot be seen from here.

## Cause chain (5 whys)
1. Why open 9.6 h? It never got green CI.
2. Why not green? Each fix was a guess about browser layout that
   only CI could check.
3. Why only CI? Workers have no browser (#694).
4. Why did it go on? Extra runs past the cap are unbounded: each
   new review starts one more.
5. Why not noticed earlier? Nothing flags a PR for its AGE; the
   scorecard is read the next day.

## Proposed fix (not done here, needs the manager's decision)
- A. Bound the extra runs (for example MAX_FIXES + 3). Past it the
  cap item says "take over or split the card", and the manager
  does the layout change by hand with a browser. Policy change in
  `tools/route-cards-to-workers` `fix()`; it needs a test in
  `tests/test_route_fix_cap.sh`.
- B. A worker-alarm line "OLD PR" when a worker PR is open more
  than the scorecard limit (4 h), so it is seen the same day.
- C. Fix #694 (node in the browser image): this is the root of
  the long loop and the biggest saving.
- D. For the 09:07 to 11:20 gap: read the router journal for
  card #844 (not readable by a worker).
