# 0196: the failed-gsu-run watcher runs every 15 min, not every minute (#2570)
<!-- Index: 0196 watch-gsu-runs runs on the 15-min clock tick -->
Topics: deploy-and-services

Status: accepted, 2026-12-23. Part of #1728.

## Context
`watch-gsu-runs.py` ran from its own user timer every minute (#97). The clock user runner (decision 0190) ticks every 15 min, and the aim of #1728 is one clock instead of many timers.

## Options
1. Keep the minute timer. No change, but one more timer outside the clock.
2. Fold it into `modules/clock/user-jobs.d` (`every: 1`): it runs once per 15-min tick.
3. Fold it and add a faster clock tick just for it. More moving parts than the gain.

## Choice
Option 2. The job file is `claude-watch-gsu-runs`; the installer now removes the old unit pair instead of writing it (the name is in retired-units.txt too).

## Why
The watcher only turns a failed gsu step into a P1 secretary item. That item asks Claude for a fix plan, and the fix runs only after the user gives a fresh yes. A failure noticed up to 15 min later instead of 1 min changes nothing the user can act on sooner: the run is already over, and no step reruns on its own. Stale-run detection (a log quiet for 5 min, `GSU_STALE_SECS`) just fires at the next tick. The watcher keeps its own seen-state, so a missed minute loses nothing.
