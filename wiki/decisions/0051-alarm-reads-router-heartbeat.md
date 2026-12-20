# 0051: worker alarm reads the router heartbeat
<!-- Index: 0051: worker alarm reads the router heartbeat (#275) || accepted, changes the idle-alarm plan -->

Status: accepted 2026-12-13 (#275). Plan: [worker-idle-alarm.md](../plans/worker-idle-alarm.md). Changes that plan's data sources.

## Context
The plan had `tools/worker-alarm` read the board's Queued worker-ok cards itself to detect NO CARDS, START FAILS and PR CAP. That repeats the router's own card selection (priority, pin, labels, open-PR cap) in a second place, where the two can drift apart.

## Options
A. Alarm queries the board and GitHub itself, as planned.
B. The router writes a heartbeat file each run: the time, and per worker the reason it got no card (`no-cards`, `start-fails` with the cards, `cap`, `limits`). The alarm reads that file plus routes.db and the workers' status files.

## Choice
B. `tools/route-cards-to-workers` writes `router-heartbeat.json` (env `ROUTE_HEARTBEAT`); `tools/worker-alarm` reads it.

## Why
- One place decides why a worker got no card, so the alarm says exactly what the router saw.
- The alarm makes no network calls: fast and safe for a 2-minute timer.
- The same file is the ROUTER DEAD signal: missing, corrupt or older than 6 minutes.
- Two smaller changes from the plan: LONG fires after 70 min (route-start stops a run at 60, so a longer run means the stop failed), and CRASHED fires whenever the process is gone, PR or not (the router should have freed the row either way).
