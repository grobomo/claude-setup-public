# Alarm runbook: who acts, first step (#1172)
<!-- Index: Alarm runbook: owner and first action per alarm (#1172) -->

Every alarm line in the app (from `tools/worker-alarm show` and the office watchdog) has an owner and a first action here. The watchdog escalates a line that stays up (decision [0107](../decisions/0107-watchdog-escalation-on.md)): a secretary item at its 2nd run in a row (10 min), then a comment on the card. Plan: [alarm-resolution](../plans/alarm-resolution.md).

Owner "manager" means the manager Claude acts; "user" means it goes to Pending approval.

## Router and queue

- ALL IDLE / NO CARDS (manager): workers have no startable card (not manager, not blocked). Write "Plan:" specs on Queued cards now (worker priority 1). Never refill by hand from an empty-queue bug: fix the router.
- ROUTER OFF (manager): `ROUTE_ENABLED` is not 1 in the wake env. Find who turned it off (changelog) before turning it on.
- ROUTER DEAD (manager): no router heartbeat (check `claude-wake.timer` and `ROUTE_ENABLED`), or routes.db unreadable (check disk space and the file; never delete the db).
- ROUTER ERRORS (manager): router steps fail. Read the router log for the named step; fix the step, not the alarm.

## One worker

- START FAILS (manager): starts for the card fail. Read the route log in `ROUTE_OUT`; fix the cause (login, exam, disk).
- PR CAP (manager): the worker's PRs wait for review. Only fires when ROUTE_MAX_OPEN_PRS is set above 0; the default is no cap (#1174, decision 0108). Review them now ([review-worker-prs](review-worker-prs.md)).
- STUCK PR (manager): fix runs used up. Read the failing check; take the PR over, send a sharper spec, or close it and re-spec the card (example: #844, diagnose first). Under a P0 the router holds a non-P0 card's fix (#555), so those PRs show as one "held by P0: #C PR P, ... (fix waits for the P0 to end)" line that never fires (no master-log or pain item); STUCK PR returns after the P0 (#4585).
- CRASHED (manager): process gone, router did not clean up. Check the route log; the router frees the row on its next run, else report a router bug.
- HOST-BUSY (manager): the router holds a worker because load or memory is high; the line names the top 3 CPU users. Check they are expected (load test, CI); stop a stray burner by hand. The alarm never kills.
- LONG / HUNG (manager): long run or no new step. Look at the worker's last steps; stop it only if it loops.
- EXAM FAILED (manager): fix the cause, then re-run `run-worker-exam`.
- no-card-stop stopped WORKER card #N (manager, a line from `tools/reap-worker-orphans`, #1669): the reaper stopped a live run because card N has no row in the board Now column. First step: check card N moved to Verify or Done (then the stop is right). If it is still in progress, the board Now column lagged: raise `NOCARD_MIN_AGE` (default 900 s) and re-queue the card. The reaper fails open if the board read fails. See [reap-worker-orphans](reap-worker-orphans.md) and lesson 1669.
- LOW-SUPPLY or SLOW-DISPATCH that looks like ALL IDLE but is false (manager, from `tools/worker-alarm`, #1668, lesson 1420): (1) a router tick that lost the router lock is logged as state "error", why "lock-held", with queued_ok 0; it carries no verdict, so the alarm skips it (lock_held in tools/worker-alarm). Before the fix it counted as a free worker with no cards. (2) the admission gate waits 180 s (settle) between starts; the SLOW-DISPATCH limit `ALARM_DISPATCH_S` is 240 (settle + 60), so a normal gap does not fire. First action: read the last tick rows (`ROUTE_HISTORY`); if the rows are lock-held or the gap is under 240 s, ignore the line. If real ticks show no startable card or a gap over 240 s, treat it as ALL IDLE or NO CARDS above.
- NOT LOGGED IN (user): Claude login missing; the user logs in as that worker via gsu.
- remote:HOST:down (manager, from the watchdog): the remote host did not answer `worker-ctl status` over ssh. Check the host (VPN, reboot); its cards stay with the router.

## GitHub quota

- gh limit: REST core ... (manager, from `tools/alert-gh-limit`, #1582): the one gh login has under 10% of its REST quota (or GraphQL under 20%). `gh-limit-alert.timer` runs `tools/gh-limit-check` every 10 min and raises ONE alert per quota window. The alert names the top caller of the last hour: stop or slow that tool (`tools/gh-limit-check --hourly`, `--by-parent`). The quota refills at the "resets HH:MM" time; shim coverage is #820.

## PRs and deploys

- OLD PR (manager): an UNREVIEWED worker PR open over 4 h. Review, send back, or close it today. Approved PRs waiting in the merge queue give no alarm (#1425). Under a P0 a plain non-P0 PR is skipped (#1838), but not one that touches a protected path (it waits on the manager's OK) or that an "After:" line of the P0 card or a `p0-of-N` card names; a failed lookup alerts (#4717).
- MERGE STALLED (manager): the queue head is approved, CI green, and nothing merged for 90 min (ALARM_QUEUE_STALL_MIN). Check the merge train; the line names the PR (#1425).
- STUCK APPROVED (manager, #4117, RCA 0043): a PR with an OK on its head has had a merge conflict for 60 min (`ALARM_STUCK_APPROVED_MIN`); one line per PR and head. Its conflict rebases are used up, so no run comes and the sweep logs "has a conflict, waits on the manager". Rebase it or close it.
- deploy:* (manager, from `tools/deploy-main`; plan step 1): main could not be deployed to the live tree. Read the deploy log; fix the tree or the merge, never force.
- deploy-main: merge lock busy for N runs (manager, #1576): merges held the merge lock past the 120 s wait 3 ticks in a row, so main is not deployed. Find the holder (`fuser` on the merge lock), let it finish or stop a hung merger; the next tick deploys.
