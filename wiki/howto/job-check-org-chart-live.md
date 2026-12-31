# Job: check-org-chart-live
<!-- Index: Job check-org-chart-live || daily check that every running part on this host has an org chart entry (#4420) -->

- Does: lists this host's user units, timers, cron lines and `claude` processes; each one the org chart does not name raises one pain signal (kind org_chart_unknown_part). Parts that are OS only are skipped.
- When: daily at 05:30 from clock-user-jobs.
- Reads/writes: reads systemd user state, cron and the process list, plus the chart page and the worker roster; writes nothing.
- Log: its output line in the cleanups log ("BOARD ITEM" lines, one per unknown part).
- Turn off: delete modules/clock/user-jobs.d/check-org-chart-live.json to stop it.
