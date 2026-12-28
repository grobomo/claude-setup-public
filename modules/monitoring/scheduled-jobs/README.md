# Scheduled jobs view

Lists every systemd timer on the server (Claude's user timers
and the distro's system timers) in one place, grouped by how
often it runs. Since #2645 it also lists each job of the
clock's user lanes (`modules/clock/user-jobs.d`, 15-min tick,
and `user-jobs-fast.d`, 1-min tick) as a `(clk)` row: read
with `jobs.py --list-jobs`, period = tick x `every` (or daily
`at`), `next` a guess (`approx`). Failed jobs come first. Answers "what runs when,
and did it work?" without reading 20 unit files (#193).

Plan: [schedule-view](../../../wiki/plans/schedule-view.md)

## Parts

- `list-scheduled-jobs.py`: the timer view (text and `--json`).
- `tests/`: fake `systemctl`, `journalctl` and runner tests.

## Use

```sh
S=modules/monitoring/scheduled-jobs
$S/list-scheduled-jobs.py
```

Example (shortened):

```
every 2min
  claude-wake                  ok
    last Sat 05:22  next Sat 05:24

every 1min
  run-health-checks            ok
    last Sat 05:22  next Sat 05:23
    checks (9):
     disk-memory           15m :10
     vpn-snapshot           1h :59

daily 00:00
  logrotate (sys)              ok
    last Sat 00:54  next Sun 00:58
```

- `--json`: the same data for the
  Schedule page, plus per job (#237):
  - `specs`: every OnCalendar line,
    monotonic specs, Persistent,
    RandomizedDelaySec, AccuracySec.
  - `runs`: exact run times (epoch s,
    next 400 days) from
    `systemd-analyze calendar`. A
    1-min job is cut at 3000 runs
    (`complete_until`). Absent if
    systemd-analyze fails: the app
    then projects next + period.
  - `approx`: the time drifts
    (monotonic or random delay).
  - `history` (#237 step 3): past
    runs from the journal, last 3
    days, oldest first:
    `{at, ok, result}`. `ok` is
    null while no end record is
    seen (running).
  - `gaps`: OnCalendar due times
    with no run within 90 s plus
    jitter. Checked only after the
    first run seen. Persistent: a
    later run is the catch-up, so
    only due times after the last
    run count. Monotonic: never.
  - Top level `history`: `since`
    (epoch s) and `cut` (scopes
    whose read hit the cap: 20000
    records or 8 s; the oldest
    are dropped).
  - `checks`, `checks_error` (#536),
    on the run-health-checks job
    only (its timer, else its clock
    lane row, #2645): each health
    check `{name, every, slot, at}`
    from
    `run-health-checks.py --list`;
    `at` is the local minute (":10")
    or "slot N". The text view lists
    them under that row. If --list
    fails, `checks` is empty and
    `checks_error` says why; the
    rest of the view is unchanged.
- `--from EPOCH` (with `--json`):
  expand from that time.
- `--check-repo DIR`: also lists repo `*.timer` files that
  are not installed (exit 1), and adds each user job's
  module folder to the JSON (its `.timer` file, else the
  install script that writes it).

No setup: it only reads `systemctl list-timers`,
`systemctl show` and `journalctl` (no root). Python 3 only.
System jobs' history needs journal read access (group
`systemd-journal`, see systemd-journald.service(8)); without
it they get an empty `history` and no gaps.

## Tests

```sh
$S/tests/test_list_scheduled_jobs.sh
```

A fake `systemctl` covers: grouping by period, failed first,
system jobs, never-run jobs, 38 columns, the repo check, and
errors. Mutants caught: no failed-first sort, repeated
`TimersMonotonic=` lines not joined, system timers skipped,
installed timers reported missing, installer not preferred.

Health checks row (#536) uses a fake runner (`HEALTH_RUNNER`):
checks listed under the row in 38 columns, JSON keys on that
job only, --list failing / crashing midway / missing / rc 2,
local minute at +05:30, no runner call without the timer.
Mutants caught: wrong scope, rc 1 taken as ok, offset ignored,
no name cut, rc 2 warning dropped, add_checks not called.

Journal history (#237 step 3) uses a fake `journalctl` and
`systemd-analyze`: past runs, failed result, gap found,
Persistent catch-up not a gap, the 20000-record cap and the
time cap, journalctl missing. Mutants caught: cap dropped,
Persistent skip dropped, "Finished" record ignored.

Pacing (decision 0247): a job's own period above is its cadence only; others wait on a 1-min lane or act on an event, never on the slow clock lane.
