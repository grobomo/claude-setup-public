#!/bin/sh
# install-heartbeat.sh v3
# Installs the server heartbeat (card #46): a timer that updates one
# GitHub issue every 15 min. The check runs on GitHub
# (.github/workflows/check-heartbeat.yml in the same repo: your PUBLIC
# fork, free CI; decision 0026). Forks: enable scheduled workflows in
# the Actions tab first (GitHub turns them off in forks).
#
# Usage:  sh install-heartbeat.sh OWNER/REPO
#         Run as your normal user. Safe to re-run.
# Steps: checks gh login and `systemctl --user`; creates the labels
# `heartbeat` and `server-down`; finds or creates the heartbeat issue;
# saves repo + issue number to ~/.config/claude-setup/heartbeat.env;
# enables the timer and the on-server manager-session alarm (#304);
# sends one heartbeat now.
# Undo:
#   systemctl --user disable --now send-heartbeat.timer
#   systemctl --user disable --now check-manager-session.timer
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

REPO=${1:-}
case "$REPO" in */*) ;; *)
  box "HOW TO RUN THIS SCRIPT" "" "sh install-heartbeat.sh \\" "  OWNER/REPO"; exit 2 ;;
esac
[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
GH=${GH_BIN:-$HOME/.local/bin/gh}
[ -x "$GH" ] || GH=$(command -v gh || true)
[ -n "$GH" ] || fail "GitHub CLI (gh) not found."
"$GH" auth status >/dev/null 2>&1 || fail "gh is not logged in."
systemctl --user show-environment >/dev/null 2>&1 \
  || fail "systemctl --user does not" "answer (see config-snapshot" "installer for the repair)."

box "STEP 1 of 3: LABELS AND ISSUE"
"$GH" label create heartbeat -R "$REPO" --force \
  -d "Updated by the server every 15 min" >/dev/null
"$GH" label create server-down -R "$REPO" --force \
  -c B60205 -d "Opened by check-heartbeat" >/dev/null
"$GH" label create secretary-down -R "$REPO" --force \
  -c D93F0B -d "Opened by check-heartbeat: queue stalled" >/dev/null
"$GH" label create claude-stuck -R "$REPO" --force \
  -c FBCA04 -d "Claude not answering, or manager session gone" >/dev/null
# Only an issue written by the repo owner counts (public repos: anyone
# can open issues; check-heartbeat.py applies the same rule).
N=$("$GH" api "repos/$REPO/issues?labels=heartbeat&state=open&per_page=10" \
  --jq '[.[] | select(.author_association == "OWNER")][0].number // empty')
if [ -z "$N" ]; then
  TAG=$("$HERE/../../../tools/board" tag 2>/dev/null) || TAG="[L4]"  # #414: tag on its own line below (parsed by line)
  U=$("$GH" issue create -R "$REPO" -l heartbeat \
    -t "Server heartbeat" -b "$(printf '%s\nlast-seen-epoch: 0' "$TAG")")
  N=${U##*/}
fi
echo "heartbeat issue: #$N"

box "STEP 2 of 3: TIMER"
mkdir -p "$HOME/.config/claude-setup" "$HOME/.config/systemd/user"
# HEARTBEAT_WORKFLOW: the sender turns the check back on if GitHub
# disabled it (public repos: 60 days without activity).
printf 'HEARTBEAT_REPO=%s\nHEARTBEAT_ISSUE=%s\nHEARTBEAT_WORKFLOW=check-heartbeat.yml\n' \
  "$REPO" "$N" > "$HOME/.config/claude-setup/heartbeat.env"
cp "$HERE/send-heartbeat.service" "$HERE/send-heartbeat.timer" \
  "$HERE/check-manager-session.service" \
  "$HERE/check-manager-session.timer" \
  "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now send-heartbeat.timer >/dev/null 2>&1 \
  || fail "Could not enable the timer."
echo "timer enabled (every 15 min)"
systemctl --user enable --now check-manager-session.timer \
  >/dev/null 2>&1 || fail "Could not enable" "check-manager-session.timer"
echo "manager alarm on (every 5 min)"
# #1870: the off-host app check is a health check now; drop the old timer.
systemctl --user disable --now check-app-from-other-host.timer \
  >/dev/null 2>&1 || true
rm -f "$HOME/.config/systemd/user/check-app-from-other-host.timer" \
  "$HOME/.config/systemd/user/check-app-from-other-host.service"
systemctl --user daemon-reload

box "STEP 3 of 3: FIRST HEARTBEAT"
systemctl --user start send-heartbeat.service \
  || fail "First heartbeat failed:" "journalctl --user -u" "send-heartbeat"
journalctl --user -u send-heartbeat -n 1 -o cat --no-pager
