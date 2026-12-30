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
- History lines hold numbers and the counter's 60-character block reasons (hook and gate refusal texts), because the item must name reasons. No other transcript text.
- Slow hour: the daily reflection hour, 05:00 America/Chicago (set in #206 as the quiet hour). Weekly: Sunday 06:00; monthly and yearly check at 06:00 daily and skip off-days.

## Not in this record (split, see the PR)
Each worker's own daily timer, and reading claude5 and claude6 history from their host: no report path exists yet, so they are left out; the local files are listed in env FRICTION_HISTORIES.
