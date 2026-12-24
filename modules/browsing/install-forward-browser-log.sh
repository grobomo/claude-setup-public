#!/bin/sh
# deploy-rerun: run
# install-forward-browser-log.sh v2 (#892, #2588)
# forward-browser-log.sh now runs as a clock user job in the
# 1-minute lane (modules/clock/user-jobs-fast.d/forward-browser-log).
# This installer installs nothing: it removes the old minute timer
# and service. Running it twice is fine.
# Env (tests): UNIT_DIR, NO_SYSTEMCTL=1 (no systemctl calls).
set -eu
case "${1:-}" in --dry-run) echo "(dry run: would remove forward-browser-log.timer; nothing changed)"; exit 0 ;; esac
UD=${UNIT_DIR:-$HOME/.config/systemd/user}
N=forward-browser-log
sc() { [ -n "${NO_SYSTEMCTL:-}" ] || systemctl --user "$@"; }
sc disable --now "$N.timer" 2>/dev/null || true
rm -f "$UD/$N.service" "$UD/$N.timer"
sc daemon-reload
echo "removed: $N.timer (the clock runs the copy now)"
