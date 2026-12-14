# office-watchdog (#332)

Checks every Claude (manager and workers) and logs what is
wrong. Plan: [wiki/plans/office-watchdog.md](../../../wiki/plans/office-watchdog.md).

**State: step 1, dry mode.** It only checks and logs. It does not
type into tmux, start anything or post. No timer yet: run it by
hand.

## First run

    cd modules/claude/office-watchdog
    python3 check-office.py

It prints one line per problem and writes `watchdog.log` (JSON
lines), `watchdog.json` (latest) and `watchdog-state.json`
(streaks) in `~/.local/state/claude-setup` (or `$STATE_DIR`).
Worker problems come from `tools/worker-alarm show`: one alarm
system, no second set of thresholds.

## Test

    cd modules/claude/office-watchdog
    bash tests/test_check_office.sh

## Not built yet (plan steps 3 to 5)

Timer and install, the wake-script age check, escalation (secretary
item, card comment, caps), remote workers, the relay check (M4),
the STOP-ALL "stop did not finish" check, the daily score.
