# Lesson: a slow step inside a frequent oneshot timer blocks every later step, so give it its own unit (#1378)

Topics: deploy-and-services

A systemd timer does not start its service again while the last run is still "activating" (a oneshot runs until ExecStart exits). So one 10-min step (write-qa-notes) inside the 2-min secretary run held the reply relay for up to 10 min every hour.

- Rule: a step that can take longer than the timer interval gets its own service + timer; keep the frequent unit for fast work only.
- Check: `systemctl --user status UNIT` should return to inactive within one interval.
- Source: man systemd.timer, man systemd.service (Type=oneshot); #1378, #1076.
