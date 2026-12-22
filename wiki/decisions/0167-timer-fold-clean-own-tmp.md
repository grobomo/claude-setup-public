# 0167: Fold clean-own-tmp into the cleanups timer (#1986)
<!-- Index: 0167 Timer fold: clean-own-tmp into cleanups; 12 keep timers (X2) -->
Topics: deploy-and-services

Status: accepted, 2026-12-21. Part of #1728 (X2: at most 12 keep timers). Changes the "not folded" note in 0165.

## Context
`tools/inventory-timers --count` printed 13. 0165 left clean-own-tmp out because every worker user had its own copy of the timer.

## Choice
- `run-cleanups.sh` gets a daily job `clean-own-tmp` (5 min timeout), which cleans the claude user's /tmp.
- Worker users cannot be cleaned by that job (it deletes only its own files, no sudo). So `route-start` runs `clean-own-tmp.sh` in the background (niced) at each worker run start. A worker runs often, so the cadence is the same or better.
- `clean-own-tmp` leaves `worker-user-units.txt`, so no worker re-enables the old timer. The `.timer` file stays, marked `fold` in `wiki/inventory/timers.tsv`; `inventory-timers --plan` then lists its disable command.
- `tests/test_timer_count.sh` ratchet: 13 -> 12.

## Live steps (manager, after merge)
`tools/inventory-timers --plan` includes `systemctl --user disable --now clean-own-tmp.timer`; run it as the claude user and as each worker.
