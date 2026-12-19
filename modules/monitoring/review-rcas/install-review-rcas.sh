#!/bin/sh
# install-review-rcas.sh v1 (#1346)
# Weekly RCA review (#524): copies the unit files to the user
# systemd folder and enables review-rcas.timer (Sun 09:00).
# Until now this was a manual step in the README, so nobody did it.
#
# Usage:  sh install-review-rcas.sh [OWNER/NAME#N]
#         Optional arg: issue that gets the weekly summary.
#         Run as your normal user. Safe to re-run.
# Undo:
#   systemctl --user disable --now review-rcas.timer
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
systemctl --user show-environment >/dev/null 2>&1 \
  || fail "systemctl --user does not" "answer (no user session)."

box "STEP 1 of 2: FILES"
if [ -n "${1:-}" ]; then
  mkdir -p "$HOME/.config/claude-setup"
  printf 'REVIEW_ISSUE=%s\n' "$1" \
    > "$HOME/.config/claude-setup/review-rcas.env"
  echo "summary target: $1"
fi
U=$HOME/.config/systemd/user; mkdir -p "$U"
cp "$HERE/review-rcas.service" "$HERE/review-rcas.timer" "$U/"

box "STEP 2 of 2: TIMER"
systemctl --user daemon-reload
systemctl --user enable --now review-rcas.timer >/dev/null 2>&1 \
  || fail "Could not enable the timer."
echo "timer enabled (Sun 09:00)"
systemctl --user list-timers review-rcas.timer --no-pager 2>/dev/null | head -3 || true
box "DONE."
