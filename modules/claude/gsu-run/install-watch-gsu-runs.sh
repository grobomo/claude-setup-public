#!/bin/sh
# deploy-rerun: no
# install-watch-gsu-runs.sh v2 (#97, #2570)
# watch-gsu-runs.py now runs as a clock user job (every 15 min,
# modules/clock/user-jobs.d/claude-watch-gsu-runs, decision 0196).
# This installer installs nothing: it removes the old minute timer
# and service. Running it twice is fine.
#   sh install-watch-gsu-runs.sh        remove the old units
#   sh install-watch-gsu-runs.sh undo   same (kept for old notes)
# Env (tests): UNIT_DIR, NO_SYSTEMCTL=1 (no systemctl calls).
set -eu
UD=${UNIT_DIR:-$HOME/.config/systemd/user}
N=claude-watch-gsu-runs
[ "$(id -u)" != 0 ] || { echo "Run as your normal user, not root."; exit 1; }
sc() { [ -n "${NO_SYSTEMCTL:-}" ] || systemctl --user "$@"; }
sc disable --now "$N.timer" 2>/dev/null || true
rm -f "$UD/$N.service" "$UD/$N.timer"
sc daemon-reload
echo "removed: $N.timer (the clock runs the watcher now)"
