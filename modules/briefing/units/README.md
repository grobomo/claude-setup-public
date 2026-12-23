# modules/briefing/units: daily briefing timer (#2457)
<!-- Index: briefing units README || the daily briefing user service and timer, how to install and check them -->

Systemd user units (paths use %h). Part of #1728. The parent README is ../README.md.

## Files
- `post-daily-briefing.service`: a one-shot that runs tools/post-daily-briefing (5 min limit, low priority).
- `post-daily-briefing.timer`: fires at 10:00 Chicago time every day; a run missed while the host was off is made up at the next start.

## Install
No root: run `modules/briefing/install-briefing-timer.sh` as the VPS user. It copies both files, reloads and enables the timer; safe to run again.

## Check it worked
- `systemctl --user list-timers post-daily-briefing.timer` shows the next run.
- `systemctl --user start post-daily-briefing.service` posts one now; `journalctl --user -u post-daily-briefing` shows the result.
