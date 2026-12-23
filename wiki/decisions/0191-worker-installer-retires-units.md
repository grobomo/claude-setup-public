# 0191: Worker installer retires units from retired-units.txt (#2548)
<!-- Index: 0191 Worker installer retires units from retired-units.txt -->
Topics: deploy-and-services workers

Status: accepted, 2026-12-23. Part of #1728. Supersedes only the 0167 step "run it ... as each worker" (the by-hand disable); the rest of 0167 stands.

## Context
0167 asked for `systemctl --user disable --now clean-own-tmp.timer` by hand as each worker. claude2 still had the timer afterwards: a by-hand step per user is easy to miss.

## Options
1. Keep the by-hand step, add a checklist. Still missable.
2. A separate worker retire script. One more file and hook to wire.
3. `install-worker-user-units.sh` (route-start runs it before each worker run) also reads `retired-units.txt`.

## Choice
Option 3. After the copy step it reads `retired-units.txt` (read only, the same list `install-continuous-work.sh` reads). For each OLD whose `OLD.timer` is in the worker's `~/.config/systemd/user`: `disable --now OLD.timer`, remove `OLD.timer` and `OLD.service`, one shared `daemon-reload`, one line `user-units: OLD retired (#CARD)`. Exit 0 always.

## Why
One list, already used for the claude user; every worker run re-applies it, so a missed worker heals itself on its next run. A unit not installed is skipped silently, so a second run prints nothing.

## Follow-up
`clean-own-tmp` must be on `retired-units.txt` for this to remove it from workers; that file is changed by open PRs, so the line is added there, not here.
