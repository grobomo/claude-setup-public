# RCA: an approved PR with a merge conflict sat 65 min, nobody started its rebase (#4990)
<!-- Index: RCA: approved conflicting PR held || alarm had no actor, fixed in #4990 -->

Found: 2027-01-01, watchdog alert 11347 "STUCK APPROVED: PR 4170 approved at 29b2d46 but has a conflict" (65 min). Part of #4665.

## Symptom
Router rows for #4665 said "waiting for the auto reviewer" (to 16:45 CST) while PR 4170 was approved and CONFLICTING. The alarm only reached the manager queue.

## What the code shows (checked, not assumed)
- The router already turns a conflict into a run: route-prs sets fix=conflict, check() calls fix() before the wait text (tools/route-cards-to-workers, review branch). Fixture test tests/router/test_approved_conflict_rebase.py: approved + conflict starts a run with no fixes used (C1) and with the fix cap used (C2, rebase path). So the plain case works.
- The real hold for PR 4170 is not proven from code: the live router log of that hour is not readable from a worker clone. Likely holds are a P0 hold, a busy worker with no idle peer, or fix=empty while GitHub said mergeable UNKNOWN. Each prints its own text, not "auto reviewer", so the row text points at fix being empty at that tick.

## 5 whys
1. Why 65 min? No run started and nothing said why.
2. Why nothing said? The alarm had no actor: it named no expected job and its threshold (60 min) ignored whether a rebase had started.
3. Why not a test? Tests covered the alarm text and the router separately, never "approved + conflict -> a start row".

## Fix (this PR)
- Router: pinned by the new fixture test (no behavior change needed for the plain case).
- Alarm (tools/worker-alarm): STUCK APPROVED now names the expected router rebase run. Alarms the manager after 15 min (ALARM_STUCK_NOREBASE_MIN) if the router's fix_starts has no start for the PR in the last hour; if one started, the old 60 min limit stays. Tests: tests/test_worker_alarm_stuck_approved.sh C7, C8; mutant (15 -> 99) fails C4 and C7.

## Still open
Find the exact hold for PR 4170 in a live router log (a fix-run start row per STUCK APPROVED is the proof signal). Step 1 (rebase PR 4170) belongs to its worker, not this card.

## System that prevents it
Enforced by: tools/worker-alarm (STUCK APPROVED) and tests/router/test_approved_conflict_rebase.py
Proof signal: STUCK APPROVED alerts with no router fix start for the PR within 15 min: 0
Check: bash tests/test_worker_alarm_stuck_approved.sh

Lesson: wiki/lessons/4990-alarm-must-name-its-actor.md.
