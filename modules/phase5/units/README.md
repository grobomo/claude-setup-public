# modules/phase5/units: phase 5 shadow timers (#2457)
<!-- Index: phase5 units README || the five phase 5 user timers and services, how to install and check them -->

Systemd user units (paths use %h, the home directory). Each timer starts its service, a one-shot. Part of #1728. The parent README is ../README.md.

## Files
- `phase5-builds-tick.service`: runs builds_tick.py as the claude-hub group; does nothing unless the switch is shadow (2 min limit).
- `phase5-builds-tick.timer`: starts it 3 min after boot, then every 5 min.
- `phase5-planner-tick.service`: runs planner_tick.py; skips unless PLANNER_WOULD_FILE, PLANNER_FILED_CMD and HUB_SOCKET are in the env file (3 min limit).
- `phase5-planner-tick.timer`: 3 min after boot, then every 10 min.
- `phase5-review-tick.service`: runs review_tick.py (5 min limit).
- `phase5-review-tick.timer`: 3 min after boot, then every 5 min.
- `phase5-shadow-tick.service`: the replies tick, runs tools/run-phase5-shadow-tick (15 min limit).
- `phase5-shadow-tick.timer`: 2 min after boot, then every 5 min.
- `phase5-export-events.service`: runs tools/phase5-export-events, which writes the events file phase5-measure reads (low priority, 2 min limit).
- `phase5-export-events.timer`: 3 min after boot, then every 5 min.

All services read `~/.config/claude-vps/phase5-shadow.env` (the leading dash makes a missing file harmless).

## Install
No root: run these as the VPS user.
- `sh modules/phase5/install-phase5-units.sh`: builds, planner and review ticks, plus the board follower. Writes the env file once and keeps an existing one.
- `sh modules/phase5/install-shadow-timer.sh`: the replies tick.
- `modules/phase5/install-export-timer.sh`: the events export.

## Check it worked
- `systemctl --user list-timers 'phase5-*'` shows a next run for each timer.
- `systemctl --user status phase5-builds-tick.service` (or another name) shows the last run as success.
- `journalctl --user -u phase5-builds-tick` shows its output.
