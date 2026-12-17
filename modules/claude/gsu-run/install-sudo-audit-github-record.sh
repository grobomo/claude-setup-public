#!/bin/sh
# install-sudo-audit-github-record.sh v2 (#107: also retires plans that ran)
# Sets up the GitHub record of gsu runs for your user (no root):
# a systemd user path unit runs post-sudo-audits-to-github.sh whenever
# claude-sudo-window writes a new audit, and once now (catches up).
#   sh install-sudo-audit-github-record.sh OWNER/REPO   install (repo saved
#                                                       in the config)
#   sh install-sudo-audit-github-record.sh              install, config kept
#   sh install-sudo-audit-github-record.sh undo         remove the units
# Use a PRIVATE repo: audits name paths, users and commands.
# Env (tests, check-unit-drift.sh): UNIT_DIR, CONFIG, STATE_DIR,
# NO_SYSTEMCTL=1 (write the unit files only: no config needed, no
# state dir, no systemctl).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
UD=${UNIT_DIR:-$HOME/.config/systemd/user}
CONFIG=${CONFIG:-$HOME/.config/claude-setup/sudo-window.env}
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
N=claude-sudo-audit-post
sc() { [ -n "${NO_SYSTEMCTL:-}" ] || systemctl --user "$@"; }
[ "$(id -u)" != 0 ] || { echo "Run as your normal user, not root."; exit 1; }

if [ "${1:-}" = undo ]; then
  systemctl --user disable --now "$N.path" "$N.timer" 2>/dev/null || true
  rm -f "$UD/$N.path" "$UD/$N.service" "$UD/$N.timer"
  systemctl --user daemon-reload
  echo "removed (config and posted issues kept)"; exit 0
fi

if [ -n "${1:-}" ]; then
  case "$1" in */*) ;; *) echo "Usage: sh $0 OWNER/REPO"; exit 2 ;; esac
  mkdir -p "$(dirname "$CONFIG")"
  echo "REPO=$1" > "$CONFIG"; chmod 600 "$CONFIG"
fi
[ -n "${NO_SYSTEMCTL:-}" ] || [ -s "$CONFIG" ] || { echo "No config yet. Usage: sh $0 OWNER/REPO"; exit 2; }
GH=$(command -v gh) || { echo "gh (GitHub CLI) not found"; exit 1; }
mkdir -p "$UD"
[ -n "${NO_SYSTEMCTL:-}" ] || mkdir -p "$ST/sudo-audits"

cat > "$UD/$N.service" <<EOF
[Unit]
Description=Post new gsu run audits to GitHub issues

[Service]
Type=oneshot
# gh lives in $(dirname "$GH"); user services get a short PATH
Environment=PATH=$(dirname "$GH"):/usr/local/bin:/usr/bin:/bin
ExecStart=-/bin/sh $HERE/retire-ran-sudo-plans.sh
ExecStart=/bin/sh $HERE/post-sudo-audits-to-github.sh
EOF
cat > "$UD/$N.path" <<EOF
[Unit]
Description=Watch for new gsu run audits

[Path]
PathChanged=$ST/sudo-audits

[Install]
WantedBy=default.target
EOF
# Retry: the path unit fires only on a NEW audit file, so a failed post
# (e.g. GitHub rate limit) would wait for the next gsu run (seen
# 2026-12-06: 4 h, card #60). Hourly re-run; posted audits are skipped.
cat > "$UD/$N.timer" <<EOF
[Unit]
Description=Retry unposted gsu run audits hourly

[Timer]
OnCalendar=hourly
RandomizedDelaySec=5min

[Install]
WantedBy=timers.target
EOF
sc daemon-reload
sc enable --now "$N.path"
sc enable --now "$N.timer"
sc start "$N.service" || echo "first run failed: journalctl --user -u $N"
echo "installed: $N.path watches $ST/sudo-audits"
