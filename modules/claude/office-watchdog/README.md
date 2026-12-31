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

## Alarm keys keep only the kind (#2665, #2975)

A key is what streaks count by, so text that moves while a fault lasts is cut from it: the reason of `OLD PR`, the % of `DISK`, the list of `RETIRED-KEY`, everything after `ALL IDLE:`, `ROUTER DEAD:` and `ROUTER ERRORS:`, and the worker names of a `LOW-BUSY fleet:` line. Each such change used to start a new alarm.

## Rule gate (#4321, decision 0296)

Each run (not while `STOP-ALL` is set) reads the manager's task line, the card's labels (cached 10 min in `rule-labels.json`) and the manager's tool calls since the last run (newest transcript in `TRANSCRIPT_DIR`, else the manager's project dir). It finds four breaks: `rule:worker-card` (task card is not a manager card), `rule:assigned-work` (the card or its parent is assigned to a worker), `rule:root` (sudo, su, pkexec, run0 or a write to /etc, /usr or /root in command position; quoted text and heredocs are skipped) and `rule:manager-manages` (Edit/Write under tools/, modules/, tests/ or .github/ while not on a manager card). Each break is a line in `manager-rules.log`; one secretary alert item per key per 6 h (`add-local alert`, with the user's words and what to do) goes to the manager, never the user or GitHub. This does not wait for `WATCHDOG_ESCALATE`. `check-office.py --facts` prints `Manager rule breaks 24h: N (top: RULE)` for session facts. An error in the gate only logs `rule_skip`.
