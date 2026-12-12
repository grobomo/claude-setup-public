#!/bin/sh
# install-repo-fingerprints.sh v1
# Daily: fingerprint every old repo of OWNER (refs only, no
# clone) and open a P1 board card if one changed, appeared or
# went away. The baseline lists repo names: keep it PRIVATE.
#
# Usage:  sh install-repo-fingerprints.sh OWNER BASELINE.md
#         Run as your normal user. Safe to re-run.
# Undo:
#   systemctl --user disable --now \
#     check-repo-fingerprints.timer
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

OWNER=${1:-}; BASE=${2:-}
if [ -z "$OWNER" ] || [ -z "$BASE" ]; then
  box "HOW TO RUN THIS SCRIPT" "" \
    "sh install-repo-fingerprints.sh \\" \
    "  OWNER BASELINE.md"; exit 2
fi
[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
GH=${GH_BIN:-$HOME/.local/bin/gh}
[ -x "$GH" ] || GH=$(command -v gh || true)
[ -n "$GH" ] || fail "GitHub CLI (gh) not found."
"$GH" auth status >/dev/null 2>&1 || fail "gh is not logged in."
C=$HOME/.config/claude-setup
COMMS=$(sed -n 's/^COMMS_REPO=//p' "$C/comms-app.env" \
  2>/dev/null || true)

box "STEP 1 of 3: BASELINE"
if [ -f "$BASE" ]; then
  echo " kept: $BASE"
else
  GH=$GH python3 -I "$HERE/check-repo-fingerprints.py" \
    "$OWNER" "$BASE" --init \
    --exclude "$HERE/../../../wiki/inventory/projects.md"
fi

box "STEP 2 of 3: CONFIG AND UNITS"
mkdir -p "$C"; chmod 700 "$C"
( umask 077; printf 'REPO_OWNER=%s\nREPO_BASELINE=%s\nCOMMS_REPO=%s\n' \
  "$OWNER" "$BASE" "$COMMS" > "$C/repo-fingerprints.env" )
chmod 600 "$C/repo-fingerprints.env"
U=$HOME/.config/systemd/user; mkdir -p "$U"
cp "$HERE/check-repo-fingerprints.service" \
  "$HERE/check-repo-fingerprints.timer" "$U/"
systemctl --user daemon-reload
systemctl --user enable --now \
  check-repo-fingerprints.timer >/dev/null

box "STEP 3 of 3: FIRST RUN"
systemctl --user start check-repo-fingerprints.service || true
journalctl --user -u check-repo-fingerprints -n 5 \
  --no-pager -o cat
box "DONE. No output above = no change."
