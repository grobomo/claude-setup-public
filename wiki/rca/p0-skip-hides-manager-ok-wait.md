# RCA: the P0 skip of the OLD PR alert hid a PR waiting on the manager's OK (#4717)
<!-- Index: RCA: P0 skip hides a manager-OK wait || fixed in #4717, part of #1728 -->

Found: 2026-12-31, planner draft dl-47b6636c. Part of #1728. Builds on #1838.

## Symptom
PR 3980 (card #3260, protected path tools/board) opened 02:53Z, got the manager's OK at 15:16Z, and its first OLD PR line came at 15:17Z: 12 h of silence. Meanwhile P0 cards #4567 and #4493 waited on "After: ... PR 3980".

## 5 whys
1. Why no alert for 12 h? tools/worker-alarm skips the OLD PR line for a non-P0 card's PR while a P0 runs.
2. Why the skip? #1838: the router holds a non-P0 card's fix runs until the P0 ends (#555), so a PR needing a fix is not the worker's fault.
3. Why did it cover this PR? The skip tested only "P0 on, card not in the P0, no .ok". It assumed every PR without an OK waits for a fix run.
4. Why wrong? A protected PR's next step is the manager's OK, which no P0 hold touches; and a P0 card can wait on a PR through its After: line, so the P0 itself is blocked by the silent PR.
5. Why no test? The #1838 tests (H1-H5) covered only card labels; no case had a protected PR or an After: line, and the default lookups were never exercised.

## Options
Reddit: not asked (internal state).
A: drop the skip (brings back #1838 noise for plain worker PRs). B: no skip when the PR touches a protected path (tools/check-protected-paths exit 1 or 4). C: no skip when a P0 card's After: line names the PR. Chosen: B and C together. The skip stays only for a plain worker PR nobody waits on, where the hold is real. Any lookup failure alerts (fail closed), as card_in_p0 does.

## Fix
- tools/worker-alarm: pr_needs_manager (PR files through check-protected-paths), p0_after_prs (After: lines of the P0 card and open p0-of-P0 cards), both read only when a PR would be skipped.
- Tests: tests/test_worker_alarm_p0_manager_ok.sh (protected alerts, After: named alerts, plain PR silent, both lookups failing alert, approved PR unchanged). Mutants: drop the protected check, drop the After: check: each fails a test.
- Proof signal: a protected PR open over 4 h under a P0 shows an OLD PR line.
