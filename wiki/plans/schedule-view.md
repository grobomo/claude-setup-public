# Plan: schedule view for all timers (#193)
<!-- Index: Schedule view for all timers (#193) || built (steps 1-3) -->

Status: done 2026-12-15 (#193): list-scheduled-jobs.py and the /schedule page built; check covered by --check-repo; health-check rows (#536).

Ask (user, #169 -> #193): one place that shows every scheduled job, and if possible one master timer per period (1 min, 5 min, hourly, daily) that runs all jobs of that period.

## Facts (checked 2026-12-11)
- 16 user timers (Claude's jobs) and 5 system timers (distro: dnf-makecache, logrotate, tmpfiles, raid-check, fstrim). `systemctl --user list-timers --all`, `systemctl list-timers --all`. No cron (`crontab -l` is not allowed for the user).
- systemd 257 prints timers as JSON: `systemctl --user list-timers --all -o json` (fields: unit, activates, next, last, in microseconds). No root needed, also for the system list.
- The period is not in that JSON; it is in the unit (`systemctl cat X.timer`, `OnCalendar=`/`OnUnitActiveSec=`).
- Existing tools (not vetted): Cockpit has a timers page (distro package, not installed; a desktop-style web UI on its own port) ([Cockpit wiki](https://github-wiki-see.page/m/cockpit-project/cockpit/wiki/Feature:-Systemd-timers)); [systemd-timer-manager](https://github.com/cwhit-io/systemd-timer-manager) (Cockpit plugin, small project). Reddit (quarantined summaries: r/selfhosted, r/linuxadmin, r/systemd): nothing on topic.

## Master timers: pros and cons
- Pro: fewer units to read.
- Con: one job that hangs or fails delays or hides the others; systemd today gives each job its own log, exit status, timeout and "failed" state.
- Con: several jobs use a random delay on purpose (spread load, GitHub API limits); a shared timer fires them all at once.
- Con: the 1 min jobs are on different clocks for a reason (boot-relative vs calendar).
- So: keep one timer per job, and solve "a timer gets lost" with the view below plus a check.

## Design
1. `list-scheduled-jobs.py`: reads both JSON lists and each timer's `On*=` lines, prints one table grouped by period (every 1 min, 2-5 min, 15-30 min, hourly, 6 h, daily, weekly): job, last run, next run, result (from `systemctl show -p Result`), and the GitHub issue that made it (from a `Documentation=` line or the module README).
2. Todo app: a "Schedule" page in the ? menu (#192), same data as JSON, refreshed on open. Failed jobs shown first, in red.
3. Check: a test fails when a repo module installs a `.timer` that is not in the module list the view uses, so a new timer cannot be missed (same idea as #166).

## Tests
Fake `systemctl` JSON: grouping by period, failed job on top, a timer missing from the list makes the check fail. Mutants: drop the failed sort, skip system timers.

## Install
No new packages, no root. Ships with the app.

## Undo
Remove the page and the script; timers are unchanged.

## Progress
- 2026-12-12: step 1 built: `modules/monitoring/scheduled-jobs/list-scheduled-jobs.py` (table or `--json`, `--check-repo` lists repo timers that are not installed, exit 1). Tests: 13 checks, 5 mutants caught.
- 2026-12-12: step 2 built: `/schedule` page in the todo app (? menu -> Schedule), failed first in red, then by period; 30 s cache. Tests SC1-SC6 in `tests/test_serve_comms_app.sh`.
- Deviation: "the GitHub issue that made it" became the module folder. No timer has a `Documentation=` line (checked with `systemctl --user cat`), and the folder leads to the README, which names the issue.
- 2026-12-15: health checks (#536, health plan step 9): the run-health-checks row lists each check from `run-health-checks.py --list` (name, period, local minute), in the text view and on the app page; a failing --list shows as a "!" line on that row only.
- Step 3 (check) is covered by `--check-repo`: the page lists repo timers that are not installed.
