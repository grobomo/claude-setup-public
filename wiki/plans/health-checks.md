# Plan: health checks from one manifest (#166)

Ask (user, #166): "plan it". Then: "Run it every minute, but schedule most tasks every 5 min. Stagger them to avoid overwhelming server".

Related: [qa-watch.md](qa-watch.md) (Verify watch), [schedule-view.md](schedule-view.md) (#193, list of all timers), [heartbeat.md](heartbeat.md), [self-management.md](self-management.md). This plan adds the checks; schedule-view stays the place to see the timers.

## Facts (checked 2026-12-11)
- 16 user timers today (`systemctl --user list-timers --all`), each with its own unit and log. Their failures show only in `systemctl --user --failed`, which nobody reads unless asked.
- schedule-view.md chose one timer per job (no master timers). This plan does not change the existing jobs; it adds one runner for small checks only.

## Design
1. Manifest `modules/monitoring/health-checks/checks.conf`, one line per check:
   ```
   name  every  on-fail  command
   disk  5m     post     check-disk 90
   ```
   `every` is 1m, 5m, 15m, 1h or 3h. `on-fail` is `post` (goes to the Health issue) or `log` (journal only).
2. One user timer, `run-health-checks.timer`, fires every minute (`OnCalendar=*:*:00`, `AccuracySec=1s`).
3. Stagger: a check runs when `minute mod interval == hash(name) mod interval`. So the 5 min checks spread over the 5 minutes instead of all firing at :00, :05. The hash is fixed per name, so a check always runs on the same minute (easy to predict, shown in `--list`).
4. Each check gets a timeout (default 20 s) and runs at low priority (`Nice=10`, `IOSchedulingClass=idle` on the service). One slow check cannot block the next minute: a lock skips the run if the last one is still going, and says so in the journal.
5. Results go to `~/.local/state/claude-setup/health.tsv` (name, last run, ok/fail, short text). A failure posts only when it changes state (ok -> fail, fail -> ok), so a broken disk check does not post every 5 minutes.
6. All posts go to one pinned "Health" issue as comments. No new card per failure.
7. First checks (plain scripts, no AI):
   - every 5m: free memory, disk use, load, `systemctl --user --failed`, todo app answers on its port, secretary queue not stuck.
   - every 15m: each listed timer ran within 2x its period (from the JSON of `list-timers`).
   - every 1h: WireGuard up (no root: reads the snapshot file the VPN alert writes).
8. AI checks (Haiku) only for judgment, and rarely: the status line vs the board (#166 original bug) every 3h. Cost is shown in the usage report.
9. `run-health-checks --list` prints each check with its interval and minute; schedule-view (#193) shows it as one row.

## Tests
Fake clock and fake checks: the stagger puts 5m checks on their hash minute only; a hung check is killed at the timeout; a failure posts once, again only on recovery; the lock skips an overlapping run; a bad manifest line is reported and skipped (others still run). Mutants: drop the stagger, post every failure, drop the timeout.

## Install
User timer only, no root, no new packages. Logged in the server changelog.

## Undo
`systemctl --user disable --now run-health-checks.timer`; delete the module.

## Auto-fix (promised on #224)
When a check names a user service that failed, restart it once, check again, and post only if it still fails. Never more than one restart per state change; no root.

## Open
- Should a fail -> ok recovery post too, or only failures? Default: both (one line each).
