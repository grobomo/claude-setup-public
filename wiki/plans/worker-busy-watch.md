# Plan: worker busy watch (#1395)
<!-- Index: Worker busy watch (#1395) || reviewed, phase 1-2 cards filed -->

Status: reviewed 2026-12-18 (fresh subagent: 2 must-fix, 7 should, all folded in); building. Extends [worker-idle-alarm.md](worker-idle-alarm.md) (done); does not replace it.

## Problem

The user saw idle workers (#1395, items 3468 and 3495). The idle alarm (`tools/worker-alarm`) fires on single bad states (router dead, no cards, stuck PR, hung, crashed). It stayed quiet while workers lost hours this week to three causes it does not see:

1. **Host busy.** The router holds new runs while the 1-min load is over `ROUTE_MAX_LOAD` (4 x CPUs). On 2026-12-18 a worker's load test ran 4 CPU burners on the 2-CPU server; two other workers sat in "host-busy" until the manager killed them. route-stop missed them (#1400).
2. **Cards held by open PRs.** About 40 cards waited behind approved PRs in the merge queue; free workers found nothing to take (#1384, #1396, merge-speed work #1394, #1401).
3. **Low busy share with no single event.** Rough busy share over 3 h on 2026-12-18: claude2 76%, claude3 54%, claude4 70% (local run logs); claude5 ~25%, claude6 ~28% (VPS2, router samples only, rough). Nothing alarms on "busy 25% of the day".

## Metric

Busy % per worker per hour, on every host: minutes inside a run / wall minutes. A run is a route start/end pair (route-N, plus fix, wake and CI-fix runs) from `routes.db` and the run history, never the `as-WORKER.log` (it logs every as-worker call, e.g. `du`, rules-sync). A run left open by a crash ends at the worker's next run start or the CRASHED alarm time. Remote hosts: the runs log from #1399. An unreadable host reads "unreadable", never 0%, and never raises LOW-BUSY; two unreadable reads in a row raise one UNREADABLE line.

Lost time is split by cause: each router tick appends one small state row per worker to `router-history.jsonl` (heartbeat state: host-busy, no-cards, stopped, stop-all, exam, limits, admission hold, remote `room()` full; plus the `why()` cause A-K). The heartbeat file alone is a snapshot, so it cannot answer "for 3 h".

Report at 70% (status row), alert at 50% (LOW-BUSY). Window: 3 h with worker-ok cards queued the whole time (`queued_ok` from the rows).

## Changes

Phase 1 (one worker card, extends #1399):
1. Router state rows per tick (above) and `tools/measure-worker-busy` reading them plus run pairs, local and remote.
2. Hourly busy row in the todo app status and the session facts: `busy 3h: c2 76 c3 54 c4 70 c5 25 c6 28`.

Phase 2 (parallel worker cards, alert only):
3. HOST-BUSY in worker-alarm: a worker held host-busy for over 10 min (first-seen time kept in `worker-alarm.json`). Detect only: the line names the top 3 CPU processes by user from `ps`. No kill.
4. LOW-BUSY in worker-alarm: under 50% over 3 h with cards queued. The line gives minutes lost per state and per why cause, so it says where the time went. Shown in `show` and the status row only, not in the Stop-hook `check` (that hook must not loop).
5. No double alarms: HOST-BUSY and LOW-BUSY merge into ALL IDLE for the same worker when both hold; all go through the existing `ack` and `REPEAT_MIN`.
6. VPS2 analysis card: 24 h of claude5/claude6 numbers; name the top lost-time cause.

Phase 3 (responses, after 24-48 h of alert-only data; user's question on #946):
7. LOW-BUSY files one manager card via `tools/board add` (label manager) with the numbers. Dedupe key worker+cause+day in a state file; at most 3 per day; skip a window the manager already acted on.
8. Burners inside a live run are not orphans, so `tools/reap-worker-orphans` does not touch them. The fix for those is route-stop per-run cgroups (#1400). Reaping stays orphans-only.
9. Merge backlog response: depends on #1396 (alarm starts the batch train); not re-scoped here.

## Phases

Each item is one worker card (the Cards section below has the detail); a built one ends "(built: #N)".

1. Phase 1: router state rows and `tools/measure-worker-busy` (built: #1399).
2. Phase 1: hourly busy row in the todo app status and the session facts (built: #1206, #1404).
3. Phase 2: HOST-BUSY, LOW-BUSY, no double alarms (items 3-5) (built: #1403, #1404).
4. Phase 2: VPS2 analysis card (item 6).
5. Phase 3: responses, after 24-48 h of alert-only data (items 7-9).

## Not in scope

- New workers or hosts (more-workers.md, auto-scale-workers.md).
- Merge speed itself (#1394, #1401).

## Test

- Unit tests per alarm line with fake state rows and run pairs (pass and fail cases, incl. unreadable host, crash-open run, ALL IDLE merge, dedupe).
- Live check: after deploy, the busy row shows 5 workers; a forced 12-min host-busy (fake heartbeat file in a test dir) raises HOST-BUSY once.
- Done when: over 2 days with cards queued, no worker under 50% busy over 3 h goes without an alert or a card.

## Sources

- Command output 2026-12-18: router-history.jsonl heartbeats, `ps -u claude3`, as-claudeN.log, route-cards-to-workers line ~1106 (ROUTE_MAX_LOAD).
- Saturation as a core signal: https://sre.google/sre-book/monitoring-distributed-systems/ ("The Four Golden Signals").
