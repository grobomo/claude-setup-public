#!/bin/bash
# install-briefing-timer.sh: retire the old daily briefing user timer (#2569).
# The briefing now runs as a clock user job (modules/clock/user-jobs.d/post-daily-briefing).
# Disables and removes the old units. No root; safe to run again.
d=$HOME/.config/systemd/user
systemctl --user disable --now post-daily-briefing.timer 2>/dev/null || true
rm -f "$d"/post-daily-briefing.timer "$d"/post-daily-briefing.service
systemctl --user daemon-reload 2>/dev/null || true
