# 0063: the maintenance runner used the gsu USER, not Claude's account, so #3998 never ran
<!-- Index: RCA 0063: maintenance runner read USER= instead of PLANUSER= (security updates did not run) || run-maintenance-while-claude-stopped.sh paused and waited in the wrong home; fixed in #4144, part of #1728 -->

Found: 2026-12-29, planner draft dl-b3aec77b. Part of #1728.

## Symptom
Card #3998 (security updates) ran through gsu (run 20261229-154504): the runner paused claude2-4, then wrote "ABORTED: Claude still running after 600s; nothing was run". No dnf transaction since 2026-12-15; 21 security notices stayed pending. run.log still said QUEUE-RESULT 3998 ok, because that step only starts the detached job (#4087) and says nothing about its result.

## Cause chain
1. /etc/claude-sudo-window.conf holds `USER=` (the gsu human account) and `PLANUSER=` (Claude's own account) and `WORKERS=`.
2. run-maintenance-while-claude-stopped.sh v2 set `U` from `USER=`. Everything keyed on U then pointed at the wrong home: PAUSE, the STOP-ONE switches, the claude lock, maintenance-result.md.
3. end_workers() ends claude processes of `$WORKERS $U`. The manager session runs as PLANUSER, so it was never ended; claude_running() stayed true for the full 600 s and the run aborted.
4. WORKERS was hard-coded (claude2 claude3 claude4) instead of read from the conf, so a changed worker list would drift the same way.
5. The tests missed it because test_run_maintenance.sh and test_maintenance_pauses_workers.sh set MAINT_USER, which skips the conf lookup (the one line that was wrong).

## Other scripts checked
- start-maintenance-detached.sh: reads no account; it only starts the pinned runner via systemd-run. No change.
- apply-system-updates.sh: reads no account (no conf, no home, no SUDO_USER). No change.

## Do the planner, receptionist and router timers honor PAUSE?
No. PAUSE is read only by start-claude-work.sh (the manager watchdog) and check-manager-session.py (no alarm while PAUSE is young). run-role-agent.py (planner, receptionist) and route-start skip only on STOP-ALL; route-start also on STOP-ONE for a worker. The maintenance runner writes PAUSE and STOP-ONE, never STOP-ALL. So a `claude -p` started by a timer during the wait keeps claude_running() true. With the fix these runs are owned by PLANUSER, so end_workers() TERMs and KILLs them after the grace, but a timer can start another one inside the 600 s wait. They are short, so the wait usually clears between them; this is a risk, not seen in #3998. Follow-up (not in #4144): let run-role-agent.py and route-start skip while a young PAUSE exists, like the watchdog.

## Fix (#4144)
- U = PLANUSER= of the conf; USER= only when PLANUSER is absent. WORKERS = WORKERS= of the conf (env still overrides, for tests). MAINT_CONF points the runner at a test conf.
- tests/test_maintenance_plan_user.sh: a conf with USER=a and PLANUSER=b gives b. Mutants (read USER=, hard-coded WORKERS) fail it.
- wiki/queue/4144.steps re-pins the scripts and starts `updates` again. The card closes only when maintenance-result.md says done and dnf history shows a new transaction.

## Rule
A script that reads the gsu conf names the key it needs: USER= is the human, PLANUSER= is Claude. A test that sets the env override skips the line it should test: add one test with no override.
