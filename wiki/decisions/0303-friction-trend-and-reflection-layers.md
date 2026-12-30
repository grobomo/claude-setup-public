# 0303: friction trend, and weekly, monthly, yearly reflection (#2230)
<!-- Index: 0303: Friction trend and layered reflection || proposed -->
Topics: workers deploy-and-services

Status: proposed (accepted when merged)

## Context
The user asked (card #2230) to analyze friction once a day in a slow period, watch trends over time, have the manager decide fixes for rising ones, and reflect weekly, monthly and yearly. The goal of the upper layers is a reserved time to pause and think what an ideal system would look like. The counter is tools/count-transcript-friction (#2224).

## Options
- A. One new script for the history and trend, one new runner for the three periodic stages that reuses the daily runner's `stage()` and its output shape (facts, patterns, proposals), jobs in the shared weekly-report timer.
- B. Add the three stages inside run-daily-reflection.py, switched on by the date.
- C. Three separate timers.

## Choice
A. Scripts: `modules/claude/daily-reflection/friction_trend.py` and `run-periodic-reflection.py`.

## Why
- The poster already turns `## N. TITLE` sections into one yes|no card each and posts one comment: the periodic folders have the same shape, so it needs no change.
- B would grow a 300-line file with date switches; C adds units the shared timer already covers (#1864).
- Rules, as the card decided: record one line a day per user in a history file (mode 640, folder 750); compare the last 7 days with the 7 before, per user and per block reason; flag a rise of 50% or more AND at least 5 more counts; nothing under 14 days of history; one secretary item per user, at most one a week while the rise lasts; the item names the top 3 reasons. Monthly runs on day 1, yearly on 1 January, inside the script, so a missed timer slot never runs them on the wrong day.
- History lines hold numbers only: counts per kind (hook, gate, harness) and per hook rule id such as `P0 #1728` (matched by a strict pattern). The counter's 60-character reasons are not stored: some are tool output, and the file is group-readable (review of PR 3950). The item names the top 3 rule ids or kinds by rise.
- Slow hour for the daily record: 04:00 America/Chicago. Counted from a worker's run log (1143 lines, 18 to 30 Dec 2026, local time Chicago): run starts per hour are 16 at 04:00 (the fewest), 30 at 05:00, 18 at 18:00, 21 to 32 elsewhere. The earlier choice of 05:00 was the busiest hour. The fleet numbers from `tools/measure-worker-busy` cannot be read from a worker account (no roster there), so the manager may move the hour once it has them (edit `OnCalendar` in `install-friction-record.sh`). The trend check stays in the daily-reflection job (05:00), after every user's line. Weekly: Sunday 06:00; monthly and yearly check at 06:00 daily and skip off-days.

## Local users and workers
Each local user records on its own: `install-friction-record.sh` writes a user timer (`friction-record.timer`) that runs `friction_trend.py record` from that user's own checkout. The manager's installer runs it; `tools/setup-worker-account` step 10 runs it for each worker (so a split cannot drop it, card decision 1) and sets ACLs so the manager can read the worker's friction folder. `check`, `text` and the weekly stage read all local users' files by default. Remote workers (other hosts) have no report path yet; their files can be listed in env FRICTION_HISTORIES.
