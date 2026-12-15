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

## Remote workers (#471)

With `ROUTE_REMOTE=1` it also asks every host in the router's
roster for `worker-ctl status` over ssh (BatchMode, 10 s connect
timeout). A running route row whose remote status is not the same
running pid gives the same `CRASHED` line as a local worker. A host
that does not answer gives `remote:HOST:down` and one `alarm` event
per host per hour in `watchdog.log`. It never starts, stops or
wakes anything. Details: the docstring of `check-office.py`.

## Test

    cd modules/claude/office-watchdog
    bash tests/test_check_office.sh

## Not built yet (plan steps 3 to 5)

Timer and install, the wake-script age check, escalation (secretary
item, card comment, caps), the relay check (M4),
the STOP-ALL "stop did not finish" check, the daily score.
