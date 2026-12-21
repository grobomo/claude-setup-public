#!/bin/sh
# deploy-rerun: no
# (deploy-main re-renders its unit itself, #1144)
# install-watch-gsu-runs.sh v1 (#97)
# Runs watch-gsu-runs.py every minute as your user (no root): a
# failed gsu step becomes a P1 secretary item, so Claude writes a
# fix plan. The fix runs only after a new "yes" in gsu. Never auto.
#   sh install-watch-gsu-runs.sh        install (or update)
#   sh install-watch-gsu-runs.sh undo   remove the units
# Env (tests): UNIT_DIR, NO_SYSTEMCTL=1 (write units only).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
UD=${UNIT_DIR:-$HOME/.config/systemd/user}
N=claude-watch-gsu-runs
[ "$(id -u)" != 0 ] || { echo "Run as your normal user, not root."; exit 1; }
sc() { [ -n "${NO_SYSTEMCTL:-}" ] || systemctl --user "$@"; }

if [ "${1:-}" = undo ]; then
  sc disable --now "$N.timer" 2>/dev/null || true
  rm -f "$UD/$N.service" "$UD/$N.timer"
  sc daemon-reload
  echo "removed"; exit 0
fi
PY=$(command -v python3) || { echo "python3 not found"; exit 1; }
mkdir -p "$UD"
cat > "$UD/$N.service" <<EOF
[Unit]
Description=Queue failed gsu runs for Claude (#97)

[Service]
Type=oneshot
Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin
ExecStart=$PY -I $HERE/watch-gsu-runs.py
EOF
cat > "$UD/$N.timer" <<EOF
[Unit]
Description=Check gsu run logs every minute

[Timer]
OnCalendar=minutely
AccuracySec=10s

[Install]
WantedBy=timers.target
EOF
sc daemon-reload
sc enable --now "$N.timer"
echo "installed: $N.timer (every minute)"
