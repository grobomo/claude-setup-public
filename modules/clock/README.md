# modules/clock: the clock tick (#1762)
<!-- Index: modules/clock README || tick function, thresholds, reminders; plan rebuild-phase-2 step 1 -->

`tick.py` runs one tick against the hub. Plan: wiki/plans/rebuild-phase-2.md, section 1. Nothing here is installed or wired into live settings (Phase 5 does that; the timer and mirror are step 2).

Run: `HUB_SOCK=PATH python3 -I modules/clock/tick.py` (token from `HUB_TOKEN`, default `clock`). It prints one JSON line. Exit 0 = tick done; exit 1 = hub down or hub error, so `OnFailure=` can fire.

Per tick: `GET /time` (hub time only), a `tick` journal entry (task `clock`), scan pending deadlines, then for each one the share used = (now - created) / (due - created):

| share | sends |
|-------|-------|
| 0.5, 0.8 | message to the task (`manager` if none) |
| 1.0 | message + one pain `deadline-late` |
| 2.0 | message to `user` |

Why one per threshold: each send has Idempotency-Key `deadline-ID-PERCENT` (pain adds `-pain`), so a repeated or replayed tick sends nothing new. A clock jump sends every crossed threshold once.

Decisions: created time comes from the `deadline.created` event (the contract has no created field). All pending deadlines are scanned, not `due_before`, because reminders come before the due time. A deadline with no usable start or due time raises one `bad-deadline` pain and is skipped. `tick(hub, mirror=fn)`: `fn(result)` runs last, even when the hub is down (step 2 plugs the mirror in).

Tests: `bash tests/test_clock_tick.sh` (unit tests, scenarios `clock-reminders` and `clock-reminders-jump`, and the no-key mutation).
