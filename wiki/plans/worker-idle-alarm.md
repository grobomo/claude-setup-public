# Plan: worker idle alarm (#275)

Status: phase 1 built 2026-12-13: `tools/worker-alarm` (check, show, ack) and the router heartbeat; data sources changed by [decision 0051](../decisions/0051-alarm-reads-router-heartbeat.md). Since built: the office watchdog ([plan](office-watchdog.md), #481) runs `worker-alarm show` every 5 min, and continuous-work wires it into the Stop hook, the idle wake and session facts. The todo app row was added 2026-12-14 (#504): "Alarm: OK" or the alarm lines, first in the status area. All four places in "Where it shows" are built.

Goal: no worker sits idle or stuck unnoticed. On 2026-12-13
claude2 was idle 07:00-08:36 and nothing told the manager.
Root cause: a review row stuck after MAX_FIXES fix runs was
counted as "busy", so the router gave claude2 no new card.
The router now counts only running rows as busy and caps
open PRs per worker (ROUTE_MAX_OPEN_PRS, default 3).

## What the alarm detects

Computed by `tools/worker-alarm` from data that already
exists (no new state file for the router to keep right):
routes.db rows, the board's Queued worker-ok cards, each
worker's status JSON, and a router heartbeat.

| Line         | When                          |
|--------------|-------------------------------|
| ROUTER DEAD  | heartbeat > 6 min old         |
| NO CARDS     | worker free, 0 worker-ok      |
| START FAILS  | worker free, cards fail start |
| PR CAP       | worker at ROUTE_MAX_OPEN_PRS  |
| STUCK PR     | review row past MAX_FIXES     |
| HUNG         | running, status > 15 min old  |
| CRASHED      | running, pid gone, no PR      |
| LONG         | running > ROUTE_MAX_HOURS     |

- Not alarmed: STOP-ALL, usage limits high (by design).
- Workers come from the router's worker list, never a
  hardcoded claude2 (claude3/4 are covered when added).
- Thresholds are settings (env), defaults above; NO CARDS
  alarms after 5 min, the others after 15 min.
- Once per episode; repeats every 30 min while it lasts.
- Each line names the cards/PRs and the reason, so it is
  actionable (e.g. "claude2 START FAILS: #266 no Plan").

## Where it shows

1. Its own timer (every 2 min, no dependency on the wake
   script, which can exit early or block on dispatch).
2. Wake prompt and SessionStart facts: alarm lines FIRST.
   An alarm is also a wake trigger (like the secretary).
3. Stop hook: refuses to stop while an un-acked alarm is
   up; `worker-alarm ack WORKER MIN` snoozes (max 60 min,
   logged) so an unfixable alarm cannot loop the hook.
4. Todo app status row: "claude2: NO CARDS 12 min". Kept
   separate from the existing "idle" (no status update).

## Automation (later phases)

- NO CARDS: check tools/dispatch-queued-cards (#264) is
  enabled and healthy; alarm if it is off. No new step.
- PR CAP / STUCK PR: auto-merge of green PRs changes the
  review boundary: needs a decision record and the
  user's yes first.

## Tests

- Each line above from a fixture db/board/status dir.
- Silent below thresholds; STOP-ALL and limits silent.
- Corrupt or missing heartbeat -> ROUTER DEAD, no crash.
- Two workers, only the idle one alarmed.
- Ack snoozes; ack > 60 min refused; repeat after 30 min.
- Mutants: thresholds, STOP-ALL exclusion, ack cap,
  worker list (hardcoded name).
