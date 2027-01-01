# office-watchdog (#332)

Checks every Claude (manager and workers) and logs what is
wrong. Plan: [wiki/plans/office-watchdog.md](../../../wiki/plans/office-watchdog.md).

**State: steps 1, 3 and 4.** It checks and logs. A user timer
runs it every 5 minutes (the health check `office-watchdog` since #1890, was `office-watchdog.timer`, installed by
`modules/claude/continuous-work/install-continuous-work.sh`; the
service runs under `flock -n`, so runs never overlap). Escalation
is built but OFF by default (below). It never types into tmux or
starts anything.

If the watchdog dies, `wake-idle-claude.sh` logs
`ALERT watchdog stopped` in `claude-work.log` and adds one secretary
alert item when `office-watchdog.timer` is enabled and `watchdog.json`
is over 15 min old or missing (once per 6 h; #481). Session facts
show its age.

Parts:

- `check-office.py`: the check itself; prints one line per problem and writes the logs.
- `tests/`: tests for it (`test_check_office.sh`).
- An alert item (level 2 and urgent) ends with "Known:" lines (#4573): up to 3 wiki/rca pages and 3 open cards naming the alarm word (RETIRED-KEY -> rca 0069), then a ready `tools/delegate "ALARM: ..." --evidence FILE` line. No match, no lines. Test: tests/test_known_lines.sh.

- PR alerts owned (#4802): an alert item is not filed while a defer note names an open delegate with a card (or under 60 min old), or while an open delegate's text holds the alert's PR or card number; a deferral under 60 min old also holds. An owner with no card after 60 min lets the alert through, worded "owner dl-X has no card after N h". `--facts` adds "PR alerts owned: N by dl-X". Test: tests/test_pr_owner.sh, RCA 0194.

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

## Relay and STOP-ALL (#474)

M4: `relay:failing` (the secretary's own "failing yes" rule) and
`relay:unsent` (an outbox row unsent 15+ min). It opens
`secretary.db` read-only (sqlite `mode=ro`); it never runs
`tools/secretary`, whose `db()` writes. While `STOP-ALL` is set
everything else is silent; only `stopall:unfinished` runs:
`stop-all.status` says `stopped` but an `as-worker ... route-N`
leader (found by stop-all-claude's own `leaders()`) or the
manager lock is still there. Both use the same streaks and log.

## Escalation (#478, OFF by default)

Plan Design 6. Unless `WATCHDOG_ESCALATE=1`, it only logs a
`would_escalate` line per action and sends nothing; turn it on
after the plan's dry day (step 2) has been read.

- level 1 (first run seen): log only
- level 2: a secretary item to the manager
  (`add-local alert`); when the manager is down it comments
  instead
- level 3, manager down, or a `relay:*` key: one comment on the
  worker's card (`#N` in the key), else #262, through the
  secretary outbox (`say --as "L4 service"`)
- relay down: `ALERT-watchdog` in the state dir instead (session
  facts shows it)

Caps: one comment per key per 6 h, 3 per day. A clear logs
`fixed` only. Sends go through `SECRETARY_CMD` (default
`tools/secretary`), never raw `gh`.

## Test

    cd modules/claude/office-watchdog
    bash tests/test_check_office.sh

## Not built yet (plan steps 2, 3 and 5)

The dry day, the daily score, the CI job line (see the PR for
#476).

## Deploy alarms and the urgent tier (#1178)

Lines of `deploy-alarm.txt` (written by `tools/deploy-main`) from the last 24 h become keys `deploy:MESSAGE`, so the ladder above handles them. Lines at or before the last clean `deploy-main` run (`deploy-ok-stamp`, else the mtime of `deploy-last-commit.txt`) are ignored (#1472), so a good deploy clears the alarm. A key seen `WATCHDOG_URGENT_RUNS` (48) runs in a row sends one more secretary alert item "watchdog urgent: KEY", once per key per day. `tools/secretary` counts these as urgent. Close one with `secretary done`.
