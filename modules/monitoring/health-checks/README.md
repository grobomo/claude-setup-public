# health-checks

One manifest, one timer (#224, plan: [wiki/plans/health-checks.md](../../../wiki/plans/health-checks.md)). `checks.conf` lists each check, how often it runs and what a failure does. The clock job `modules/clock/user-jobs-fast.d/run-health-checks` (1-min fast lane, #2633; was `run-health-checks.timer`) starts the runner every minute as the transient user unit `run-health-checks-run`, and the runner runs only the checks that are due. A tick whose previous run is still active, or whose lock is held, is skipped. A check that starts failing opens one P1 card on the board (`tools/board add Queued ... --label P1`); it opens no more cards until it has passed once. No twins (#737): the runner keeps the card number after it moves the card to Verify. When the check fails again and `board is-open N` says the card is still open, it posts a comment on N (time and check text) and moves it back to Queued instead of adding a card. Card closed: a new one is opened. `gh` failing: nothing changes and the next run retries (tests stub `HEALTH_BOARD_CMD` and `HEALTH_SAY_CMD`).

## Parts
- `checks.conf`: the manifest of checks, their period and fix.
- `checks/`: the check scripts (exit 0 = ok).
- `run-health-checks.py`: the runner (stagger, timeout, lock, state).
- `../../clock/user-jobs-fast.d/run-health-checks`: the clock job that starts the runner every minute (#2633; the old timer and service are retired).
- `timer-jobs.allow`: timers `run-timer-job` may start late (shipped empty).
- `tests/`: the runner and check tests.

## Re-check after a fix (#1025)
A failed check does not wait for its next slot: while its status is `fail` it is also due 60 minutes after its last run (or after its own period, if that is shorter), until it passes. So a fix clears a daily check's alert within the hour, and the pass moves its card to Verify as usual. Cost: a failing slow check (e.g. `worker-setup-drift`, timeout 600 s) runs hourly instead of daily until fixed; other checks wait while it runs, as they already do at its slot.

To clear it right away after a hand fix, run one check now: `python3 run-health-checks.py --run NAME`. It takes the same lock as the clock job's pass (waits if a pass is going), runs NAME with its timeout, auto-fix and card rules, prints the result and updates only NAME's entry in `health.json`. Exit 0 passed, 1 failed, 2 unknown NAME (`--list` shows the names). Tests: 30a-f in `tests/test_run_health_checks.sh`.


## Timeout per check (#532)
Each check may run 20 s; then the runner kills its whole process group (so a background child cannot keep it alive) and the check fails with "timed out after N s". A slower check sets its own limit with a `TIMEOUT=SECONDS` token among its ARGS, e.g. `app-pages 6h card - SCRIPT TIMEOUT=300`. The runner takes the token out; the script never sees it. Whole seconds, 1 to 900; any other value (0, 901, 2.5, twice) makes the line a manifest error: `--list` names it and the line is skipped. `--list` shows each check's timeout. Checks run one after another, and a run that is still going makes the next minute skip, so a long timeout delays the other checks; the unit's outer stop (`TimeoutStartSec=30min`) sits above the 900 s maximum.

## Auto-repair (#245)
The `FIX` column (`-`, `restart-unit:UNIT` or `restart-app:UNIT`) lets a failed check repair itself before anyone is told. The runner runs `systemctl --user reset-failed UNIT` and `restart UNIT`, waits 30 s and runs the check again (a second try if needed). Fixed -> one closed card "health: NAME fixed by restart" (a record on GitHub, nobody paged). Still failing -> the normal P1 card, which says what was tried.

Guards (each has a test): UNIT is a `.service` file in `modules/` and not on the deny list (sudo, firewall, hardening, locks, Claude's own session units, this runner); it is `failed` or `inactive` (never while systemd itself restarts it); no `tools/ship` runs (unreadable /proc counts as running); the unit's module tree is clean (`git status --porcelain -- modules/MODULE` is empty, #533; dirty or a git error = no fix, the P1 card says "not fixing X: modules/MODULE has local changes"; tests use `HEALTH_GIT`); at most 3 tries per check per hour. `app-port` is the first check with a FIX.

## Late timer job: run-timer-job (#537)
`FIX` `run-timer-job` (no UNIT) is for `timers-overdue`. It starts, once and without waiting, the service of each overdue timer named in the check output, but only if the timer is listed in `timer-jobs.allow` (shipped EMPTY, so the line stays alert-only until the manager adds a job). Refused always: names matching DENY or JOB_DENY in `run-health-checks.py` (jobs that post to GitHub, back up configs, touch gsu run, start Claude sessions, deploy). Not started if the service is active or activating, a ship runs, or 3 starts in 24 h are used. It is never "fixed": the P1 card still opens and says what was started; the next run closes the loop. Limit: the check prints one line cut at 200 chars, so a long list of late timers may hide some. #533 (clean module tree guard) is not on main yet; add it here when it lands.

## Auto-repair of a hung app: restart-app (#530)
`FIX` `restart-app:UNIT` is for a unit systemd calls `active` while its port is dead. It acts only when the unit is `active` and the check failed (a `failed` or `inactive` unit is `restart-unit`'s job), restarts once (no `reset-failed`), waits 30 s and re-runs the check. Same guards as `restart-unit` (allow-list from `modules/`, deny list, no `tools/ship` running, RCA id and item via `record_fix`), but the cap is 3 restarts per check per 24 h, because a restart drops the app's in-memory state. Cap reached or still failing -> the normal P1 card says so.

The check `app-port` (every 5m, `checks/check-app-port.sh`) asks the todo app for `/` and passes on any HTTP status within 5 s. Host and port come from the app's env file (`~/.config/claude-setup/comms-app.env`, keys `BIND` and `PORT`, same defaults as the app), read with grep and never sourced. Tests: 24-28 in `tests/test_run_health_checks.sh`.

## RCA after every fix (#523)
Each auto-fix run (fixed or not) gets an id `CHECK-YYYYMMDD-HHMM` (UTC), saved in `health.json` under the check (`fix_ids`), and queues a secretary item "write RCA for auto-fix ID" (`tools/secretary add-local alert`; tests use `HEALTH_QUEUE_CMD`). Claude writes `wiki/rca/NNNN-*.md` with the line `Auto-fix: ID` (template: [wiki/rca/README.md](../../../wiki/rca/README.md)). The check `rca-missing` (every 1h, `checks/check-rca-missing.py`) fails, and opens a card, when an id is over 24 h old and no page has that line. Ids are kept 30 days.

## Decisions left proposed (#765)
The check `decisions-accepted` (every 24h, `checks/check-decisions-accepted.sh`) fails when a record in `wiki/decisions` still says "Status: proposed" and "manager accepts on merge". The live tree is main, so such a record is merged and the post-merge flip (`tools/accept-merged-decisions`, decision 0081) missed it. Fix: `tools/accept-merged-decisions --local FILE` in a PR. Test: `tests/test_accept_merged_decisions.sh`.

The check `report-jobs-on` (every 1h, `checks/check-report-jobs-on.sh`, #2854) fails, one line per job, when a `retired-units.d` line folds a job into `weekly-report.timer` and its enable file is missing from `~/.config/claude-setup/weekly-report.d`. The installer turns such jobs on when it retires the old timer. Test: `tests/test_report_jobs_on.sh`.

## Master log (#2925)
A failed check writes `health.check_failed` (level 1, subject = check name); a timer pass that ran checks writes `health.run_done` (level 0, pass and fail counts). Best effort via `tools/master-log`: a missing writer never changes the exit code. No rules file, so levels cap at 1.

## Files
- `checks.conf`: the manifest (format in its header and in the runner's docstring).
- `checks/`: the check scripts. Exit 0 = ok; the first output line is the reason shown in the card.
- `run-health-checks.py`: the runner (stagger, timeout, lock, state).
- No unit files: the clock job (fast lane) starts the runner (#2633).
- `tests/test_run_health_checks.sh`: fake clock, checks and card.
- `tests/test_health_checks_master_log.sh`: master-log lines (#2925).
- `checks/take-app-page-shots-offline.sh`, `checks/capture-pages-over-cdp.py`: screenshots for `app-pages` (not checks themselves). `checks/take-app-page-shots.py`: the old Playwright version, unused, deleted when `app-pages` is turned on.

## First checks
- `disk-memory`, every 15m: / and home at most 90% full, RAM at most 90% used.
- `cpu-load`, every 15m: 15-minute load at most 2 per CPU. Each run also appends one row to `~/.local/state/claude-setup/health-checks/cpu-load.csv` (#735): `time,load1,load5,load15,cpus,claude,tests` (Claude processes, running `tools/run-local-tests`). Data for a later decision on the limit or a CPU admission gate; a logging error never changes the check result, and an unreadable `/proc/loadavg` writes no row. The file keeps 30 days of rows (#793): each run drops older ones (temp file + rename), so it stays near 180 KB. Test: 13c-f in `tests/test_run_health_checks.sh`.
- Read that CSV (#735): `tools/summarize-cpu-load [CSV]` prints rows, time span, and per Claude-session count and tests-running group the average 5-min load, average and max 15-min load, and the share of rows over the limit (`MAX_PER_CPU`, default 2). Test: `tests/test_summarize_cpu_load.sh`.
- `vpn-snapshot`, every 1h: the WireGuard handshake snapshot (read by the VPN login alert) is under 10 min old.
- `rca-missing`, every 1h (#523): see above.
- `job-results`, every 1h (#2870): `checks/check-job-results.py` runs `list-scheduled-jobs.py --json` and fails, one line per job, when a job's newest run failed, it missed a due run in the last 3 h, or an entry of a run's `jobs` list (weekly-report, #2864) failed. Not the timers-overdue check. Test: `tests/test_check_job_results.sh`.
- `app-port`, every 5m (#530): see restart-app above.
- `timers-overdue`, every 15m (#520): each user timer from `modules/` last ran at most 2x its period ago (period from the unit file's `OnUnitActiveSec` or `OnCalendar`; 300 s floor). Never-run, disabled and not-judgeable timers are skipped and named in the output. Test: `sh tests/test_check_timers_overdue.sh`.

- `status-now`, every 3h (#522): the board's Now column matches the Claudes' fresh task lines (same rule as `board sync-now`, #219). Fails naming each mismatch: a task line's `#N` not in Now (Verify and Done are fine, #380), or a Now card with no fresh task line for 3600 s (sync-now keeps it 30 min, NOW_GRACE_MIN, #968, plus up to 15 min sync lag). Board unreadable: skipped, not failed. Test: `sh tests/test_check_status_now.sh`.
- `unit-drift`, every 1h (#529): each unit file from `modules/` that is installed in `~/.config/systemd/user` must equal a module copy, and no `UNIT.d` drop-in dir may hold files. One line per problem (`UNIT differs` or `UNIT drop-in: FILE`). A unit file in that dir that no module ships, no installer renders and `checks/check-unit-drift.allow` does not name gives `orphan unit: NAME (no repo source)` (#2496). Alert only, never fixes. Not-installed units are not drift. Test: `sh tests/test_check_unit_drift.sh`.
- `installed-copies`, every 1h (#893): finds installers marked `# installed-copies: --check-copies` and runs that mode; it prints one line per copy that no longer matches its repo source (`~/.claude/agents/scan-files.md`, the reddit skill). Alert only. Not installed = fine. List of all copies: wiki/inventory/installed-copies.md. Test: `sh tests/test_check_installed_copies.sh`.
- `worker-setup-drift`, every 24h (#758): runs `tools/setup-worker-account --check USER` for each local `claudeN` account and each remote roster line (`~/.config/claude-setup/workers`, via `tools/login-remote-worker --run`, `SKIP_RULES=1`). One line per problem (`claude5@vps2: FAIL board repo`); a host that does not answer gives one `claude5@vps2: unreachable` line. All OK prints nothing. Alert only, never fixes. Test: `sh tests/test_check_worker_setup_drift.sh`.
- `browser-log-tamper`, every 5m (#892): fails while the browser log forwarder's alarm file exists (the volume log was shortened or rewritten). Clear with `modules/browsing/forward-browser-log.sh --accept`. Test: `sh modules/browsing/tests/test_forward_browser_log.sh`.
- `manager-role`, every 168h (#539, more-workers step 7): runs `tools/audit-manager-role` and passes its output through; its FAIL lines are the card text. Exit 0 ok, 1 FAIL, board or open-issue list (#617) unreadable -> 1 with the line `board unreadable`. Alert only, never writes to GitHub or the board. Test: `sh tests/test_check_manager_role.sh`.

- `memory-pressure`, every 5m (#638, phase C of #636 auto-scale workers to RAM): `checks/check-memory-pressure.py 25` reads MemAvailable (`/proc/meminfo`), PSI memory some/full avg10/avg60 (`/proc/pressure/memory`), the pswpin delta (`/proc/vmstat`) and, for each `user.slice/user-UID.slice` (one per worker user), `memory.peak` and `memory.events` (oom_kill, oom_group_kill). Fails (P1 card; the runner moves it to Verify when clear, #599) when PSI full avg60 > 25 or an OOM counter of a slice went up since the last run. The card line has numbers and slice names only. Counters live in `~/.local/state/claude-setup/health-checks/memory-pressure.json` (a drop = the slice restarted, delta = the new value; first run = baseline). Each run appends one JSON line (`"kind": "memory-pressure"`) to `router-history.jsonl` (no `workers` key, so the manager scorecard skips it). It reads `memory.events`, not `memory.events.local`: oom_kill is counted in the killed process's own cgroup (a scope below the slice), so the slice's local file stays 0 ([cgroup-v2 docs](https://docs.kernel.org/admin-guide/cgroup-v2.html), and seen here: local 0, hierarchical 1). Fail-safe: no PSI, cgroup v1 or an unreadable file -> a warning in the line, that part skipped, exit 0; OOM is still judged without PSI. Note: AlmaLinux 10 kernels ship PSI off (`CONFIG_PSI_DEFAULT_DISABLED=y`); boot with `psi=1` to get it ([PSI docs](https://docs.kernel.org/accounting/psi.html)). Master log (#2941): each slice whose OOM counter went up gets one `resource.oom` line (part resources, level 2, subject = slice, text = counter and delta), best effort: a missing or failing writer changes nothing. Test: `sh tests/test_check_memory_pressure.sh`, `bash tests/test_memory_pressure_master_log.sh`.

- `app-pages`, every 6h (#528), built but OFF (commented out in `checks.conf`): `take-app-page-shots-offline.sh` (#549, [decision 0067](../../../wiki/decisions/0067-app-pages-browser-and-target.md)) runs the #187 browser image (`localhost/claude-browser`) in a throwaway container: `--network=none`, 600 MB cap, all capabilities dropped but SYS_CHROOT, a read-only copy of the repo (no `.git`). Inside, `modules/comms-app/tests/take-screenshots.sh` starts a sample-data copy of the app on loopback (never the live app: the target is the word `sample`), and `capture-pages-over-cdp.py` starts Chromium and saves a 390x844 PNG of each page over the DevTools protocol. Then `claude -p` with Haiku and read-only tools (the `stage()` sandbox of daily-reflection) answers one line: `OK` or `BROKEN: PAGE: REASON`. The OK line ends with the shot line: pages, the container's peak RAM (cgroup `memory.peak`) and seconds. Skipped (exit 0, one line, no Claude): the image is missing for the account that runs the timer, MemAvailable under 800 MB (`APP_PAGES_MIN_MB`), or STOP-ALL. BROKEN, no reply, an unclear reply or no screenshots fail with that line. Cost: the session log in `~/.claude/projects` (read by the usage report) plus a line in `~/.local/state/claude-setup/health-checks/costs.log`. Tests (fake podman, fake page, fake claude): `sh tests/test_check_app_pages.sh`, `sh tests/test_take_app_page_shots_offline.sh`.
  Before turning it on (#549 follow-up): one real run as the timer's account, `sh checks/check-app-pages.sh`; read peak RAM and seconds off the OK line, set `TIMEOUT=` (now 300, #532) to about twice the time, uncomment the line, and delete `take-app-page-shots.py` (the old Playwright version, unused now).

Later PRs (see the plan): checks that use the FIX column.

## Install (clock job, no root)
The clock fast lane runs it (`modules/clock/user-jobs-fast.d/README.md`); nothing to install here. Check: `python3 $M/run-health-checks.py --list` shows each check and its minute; `journalctl --user -u run-health-checks-run` shows results.

The P1 label must exist in the board repo (`gh label list`).

PATH (#531): the clock job passes `PATH=$HOME/.local/bin:...` to the transient unit (`-E`). The runner opens cards with `tools/board`, which runs `gh` by bare name, and `gh` lives in `~/.local/bin`; systemd's default user PATH lacks it, so without the line every card fails with "gh: not found". Test: `tests/test_clock_job_run_health_checks.sh`.

The check `login-alert-units` (every 5m, `checks/check-login-alert-units.sh`, #1095) fails when the VPN or SSH login-alert service has been in state `failed` for over 10 min. systemd resets the timestamps each timer run, so the check keeps its own first-seen-failed marker per unit under `~/.local/state/claude-setup/login-alert-failed-since/`. Tests: `tests/test_check_login_alert_units.sh`.

## Undo
Delete `modules/clock/user-jobs-fast.d/run-health-checks` and its `.json`; the next tick no longer starts it. The installer's retired-units.d line removes an old installed timer.
