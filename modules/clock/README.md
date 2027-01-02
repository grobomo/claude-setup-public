# modules/clock: the clock tick (#1762)
<!-- Index: modules/clock README || tick function, thresholds, reminders; plan rebuild-phase-2 step 1 -->

`tick.py` runs one tick against the hub. Plan: wiki/plans/rebuild-phase-2.md, section 1. Nothing here is installed or wired into live settings (Phase 5 does that).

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

## Mirror, timer and units (#1768, step 2)

`mirror.py` writes the local mirror file each tick when `HUB_MIRROR=PATH` is set (`tick.py` then also exits 1 if the file cannot be written). Body: `written_at` (hub seconds), `written_at_iso`, `hub` (`up`/`down`), `open_cases`, `running_tasks`, `newest_journal` (newest 20 entries of the clock and of running tasks, by time; the names are what `modules/runner/session-brief` reads, #1934), `waiting_user` (newest 20 waiting messages) and `waiting_user_total` (the full count, #2726). Written to a temp file in the same directory, fsync, `os.replace`: a reader never sees half a file. Hub down: the old body stays, `hub` is `down`, `written_at` stays old and `written_at_attempt` (local time, the hub clock is out of reach) is set. Left out for now: leases.

Unit drafts, not installed (Phase 5 installs them, a gsu run): `clock.service` (oneshot, `OnFailure=clock-failed.service`), `clock.timer` (`OnCalendar=*:0/15`, `Persistent=true`, `AccuracySec=1s`: a stopped host runs one catch-up tick at boot), `clock-failed.service` (logs for now; step 3 swaps in `deadman-ping fail`). Paths in them (`/run/hub`, `/var/lib/clock`, `/opt/claude-setup`) are placeholders for Phase 5.

Section 16 check "start limits and OnFailure= for oneshot timers": closed. A throwaway user timer firing a failing oneshot built from the shipped `clock.service` every 2 s started the failed unit each time (systemd 257), even at a rate far above the real 15 min; the real slot rate cannot trip the default start limit (5 in 10 s). Run: `bash tests/clock/test_onfailure.sh`.

Tests: `bash tests/test_clock_mirror.sh` (E3 unit tests, scenarios `clock-24h` and `clock-24h-jump` for E2, `systemd-analyze verify`, the OnFailure test, two mutations).

## Jobs drop-dir (#1920, part of #1728)

`jobs.py` lets timers fold into the tick. Set `CLOCK_JOBS_DIR` (and `CLOCK_STATE_DIR`, default `/var/lib/clock`); `tick.py` then runs due jobs after the tick and adds `jobs` to its JSON line. Unset = no jobs, nothing changes.

Per job: an executable `NAME` plus optional manifest `NAME.json`: `{"every": N, "timeout": SECONDS}` (defaults 1 tick, 60 s). A counter file `STATE_DIR/ticks` counts ticks; a job is due when counter % every == 0. Due jobs run one at a time in the root clock; the user-account runner (`--run-due`) runs them side by side, at most `CLOCK_PARALLEL` (default 4) at once (#2566, decision 0193). Each runs under `flock` on `STATE_DIR/NAME.lock` and its own timeout.

A job that exits non-zero, times out, has a bad manifest, or finds its lock held by a previous run raises one pain `clock-job-failed` (key `clock-job-NAME-TICK`) and is skipped. It never stops the tick or other jobs; `run_due` never raises, and a failed pain post is ignored. `tick.py --list-jobs` (or `jobs.py --list-jobs`) prints name, every, timeout.

No timer or service was moved: that is the next card. Tests: `python3 -I tests/clock/test_jobs.py`.

## Parts (#2381, part of #1728)

Every tracked top-level part of this module (a test checks the list):

- `tick.py`: runs one tick against the hub.
- `mirror.py`: writes the local mirror file each tick.
- `jobs.py`: runs the job drop-dir after the tick.
- `lane_budget.py`: the clock lane budget math (#4966): worst tick = every job plus the busiest `at` slot (picked by the estimate sum/4 + max), `lane_level` says ok, warn (over 90%) or full. Used by `tests/clock/test_user_jobs_budget.py` and the fast-lane job `check-clock-lane-room`.
- `start-detached-job`: `start-detached-job NAME MAXSEC CMD...` (#3144) starts a slow job as the transient user unit `clock-NAME-run` (`systemd-run --user`, capped by `RuntimeMaxSec`, optional `MEMORY_MAX`). A run still active is skipped. A failed or timed-out run logs one `job.failed` line via `tools/master-log` (ExecStopPost). Used by `render-private-wiki` and `sweep-needs-you`, which do the work with `--run`.
- `log-detached-result`: `log-detached-result NAME` (#3271) is the ExecStopPost of `start-detached-job`. It reads `SERVICE_RESULT` from systemd. Every run writes `CLOCK_STATE_DIR/NAME.last` (`result=R [status=N] time=UTC`, #3310) so a sensor can see a stale job; every fast-lane launcher and `start-detached-job` pass `--setenv=CLOCK_STATE_DIR` (absolute). Success logs nothing more, any other result logs one `job.failed` line naming it, plus the unit's last journal line read by `INVOCATION_ID` (`journalctl --user _SYSTEMD_INVOCATION_ID=ID`; `JOURNALCTL` overrides the command for tests), e.g. `detached run: exit-code (status 1): step failed: X`, cut to 200 characters (#3379). If the job left `CLOCK_STATE_DIR/NAME.why`, its last line replaces the journal line and the file is removed (#3511; `pain-restarts` writes its failed-steps line there). No id or a failed read: no suffix.
- `jobs.d/`: the shipped jobs (`ship-backup`, each with a `.json` manifest). Has its own README.
- `clock.service`: the oneshot unit that runs the tick.
- `clock.timer`: fires `clock.service` every 15 min.
- `clock-failed.service`: the `OnFailure=` unit.
- `install-clock-jobs-env.sh`: root script that writes `/etc/clock/jobs.env` from the manager's private values file (#2842).
- `clock.service.d/`: the `jobs.conf` drop-in that points the tick at `jobs.d/`. Has its own README.
- `user-jobs.d/`: jobs that run as the claude account, by `jobs.py --run-due` from `cleanups.timer` (#2536). Has its own README.
- `user-jobs-fast.d/`: the 1-minute lane, user jobs that need a period under 15 min (deadline-tick, secretary), run first by `cleanups.timer` (decision 0198). Has its own README.

Tests: `bash tests/test_clock_hub_readme.sh`, `bash tests/test_infra_readme_parts.sh`.

## First steps

Not installed yet: Phase 5 wires it in. To try one tick by hand:

```
HUB_SOCK=/run/hub/hub.sock
export HUB_SOCK
python3 -I modules/clock/tick.py
```

It worked if one JSON line prints and the exit code is 0. Exit 1 means the hub is down. Then run `bash tests/test_clock_tick.sh`.

## User-account jobs (#2536)
Jobs that need the claude account go in `user-jobs.d/` ([README](user-jobs.d/README.md)); root jobs stay in `jobs.d/`. `cleanups.timer` runs user-jobs.d: its job `clock-user-jobs` calls `jobs.py --run-due` every 15 min (decision 0190).

Pacing (decision 0247): a job others wait on (planner, routing, review, replies) runs from the 1-min lane or on an event, never on the slow clock lane.
