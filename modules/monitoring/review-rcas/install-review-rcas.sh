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
#   sh modules/claude/weekly-report/install-weekly-report.sh \
#     --off review-rcas
# (#1864: runs in the shared weekly-report.timer)
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

# #2964: deploy-main once passed 'install' here; refuse
# anything that is not OWNER/NAME#N.
if [ -n "${1:-}" ] && ! printf '%s\n' "$1" |
  grep -Eqx '[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[0-9]+'; then
  fail "Not an issue: $1" "Use OWNER/NAME#N."
fi
[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
systemctl --user show-environment >/dev/null 2>&1 \
  || fail "systemctl --user does not" "answer (no user session)."

box "STEP 1 of 2: FILES"
if [ -n "${1:-}" ]; then
  mkdir -p "$HOME/.config/claude-setup"
  chmod 700 "$HOME/.config/claude-setup"
  printf 'REVIEW_ISSUE=%s\n' "$1" \
    > "$HOME/.config/claude-setup/review-rcas.env"
  chmod 600 "$HOME/.config/claude-setup/review-rcas.env"
  echo "summary target: $1"
fi

box "STEP 2 of 2: TIMER"
sh "$HERE/../../claude/weekly-report/install-weekly-report.sh" \
  review-rcas >/dev/null 2>&1 || fail "Could not enable the timer."
echo "timer enabled (Sun 09:00)"
box "DONE."
