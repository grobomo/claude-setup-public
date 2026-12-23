#!/bin/bash
# install-briefing-timer.sh: install the daily briefing as a user timer (#2259). No root.
# Idempotent: cp overwrites, enable --now on an enabled timer is a no-op.
set -e
here=$(dirname "$(readlink -f "$0")")
d=$HOME/.config/systemd/user
mkdir -p "$d"
cp "$here"/units/post-daily-briefing.service "$here"/units/post-daily-briefing.timer "$d"/
systemctl --user daemon-reload
systemctl --user enable --now post-daily-briefing.timer
