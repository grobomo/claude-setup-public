# Plan: alarms get resolved, not just shown (#1172)
<!-- Index: Alarms get resolved (#1172) || step 0 done (0107), step 3 done (runbook), steps 1-2 planned -->

Status: step 0 done 2026-12-17 (decision [0107](../decisions/0107-watchdog-escalation-on.md)); step 3 done (runbook [alarm-runbook](../howto/alarm-runbook.md)); steps 1-2 done (#1178). Manager card #1172. Reviewed by a fresh subagent 2026-12-17.

## Problem

On 2026-12-17 the app showed `OLD PR: #844 PR 674 open 18 h` and `claude3 STUCK PR ... (147 min)` for hours. Nobody acted until the user asked. Findings (checked on this server, 12-17):

- Alarms clear themselves once the cause is gone (the router frees a review row whose PR closed; the PR cache in `tools/worker-alarm` lives 300 s). Display is fine; nothing made anyone act.
- The office watchdog has an escalation ladder (#478: item at streak 2, then a card comment, capped) but it was OFF since its dry day (12-14). The "read the log, turn it on" step was dropped. Root cause.
- `worker-alarm check` has no caller; `show` (app, watchdog) is the only one. Escalation belongs in the watchdog, not in worker-alarm.
- `tools/deploy-main` appends to `STATE_DIR/deploy-alarm.txt` and runs `ALARM_CMD` if set. It is set nowhere and nothing reads the file (11 lines, newest 12-16 14:24, never seen).
- Watchdog items are secretary `alert` items. `urgent()` in `tools/secretary` counts only `run` and `gsu-fail`, so an alarm item waits behind everything else.

## Steps

0. Done: `WATCHDOG_ESCALATE=1` in office-watchdog.service (0107).
1. deploy-main alarms reach the watchdog: the watchdog reads `deploy-alarm.txt` lines from the last 24 h as key `deploy:<message without time>`, so the ladder handles them. Read only, filter by date (deploy-main appends from another process; no rename). Old lines stay; a later card may rotate the file under deploy-main's own lock.
2. Urgent tier: a key with streak over `WATCHDOG_URGENT_RUNS` (default 48, 4 h at the 5 min timer) sends one more item titled "watchdog urgent: KEY", once per key per day. `urgent()` counts ready `alert` items whose title starts "watchdog urgent:". The item is closed the normal way (`secretary done`); the watchdog's existing "fixed" event does not close it.
3. Runbook: `wiki/howto/alarm-runbook.md`, one row per key family (ALL IDLE, NO CARDS, START FAILS, PR CAP, STUCK PR, CRASHED, LONG, HUNG, OLD PR, ROUTER OFF/DEAD/ERRORS, EXAM FAILED, NOT LOGGED IN, remote HOST down, deploy:*): owner, first action. The watchdog item text links to it.

## Noise rules (kept from the ladder)

- STOP-ALL: worker-alarm `show` returns nothing; no items.
- Caps: one comment per key per 6 h, 3 per day.
- Known gap: keys that embed a count ("after 3 fix runs") restart the streak when the count changes. STUCK PR also gets the router's own cap item; accepted (two items name the same fix).

## Tests

- deploy line 23 h old -> key seen; 25 h old -> ignored; same message twice -> one key.
- Streak 47 -> no urgent item; 48 -> one; 49 -> still one; next day -> one more.
- `urgent()`: "watchdog urgent:" alert counted; other alerts not.
- Fake SECRETARY_CMD in tests; no real comments.

## Cards

- A (worker-ok): steps 1 and 2 with tests.
- Step 3 is mine (manager card #1172).
