# Scheduled jobs view

Lists every systemd timer on the server (Claude's user timers
and the distro's system timers) in one place, grouped by how
often it runs. Failed jobs come first. Answers "what runs when,
and did it work?" without reading 20 unit files (#193).

Plan: [schedule-view](../../../wiki/plans/schedule-view.md)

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
- `--from EPOCH` (with `--json`):
  expand from that time.
- `--check-repo DIR`: also lists repo `*.timer` files that
  are not installed (exit 1), and adds each user job's
  module folder to the JSON (its `.timer` file, else the
  install script that writes it).

No setup: it only reads `systemctl list-timers` and
`systemctl show` (both work without root). Python 3 only.

## Tests

```sh
$S/tests/test_list_scheduled_jobs.sh
```

A fake `systemctl` covers: grouping by period, failed first,
system jobs, never-run jobs, 38 columns, the repo check, and
errors. Mutants caught: no failed-first sort, repeated
`TimersMonotonic=` lines not joined, system timers skipped,
installed timers reported missing, installer not preferred.
