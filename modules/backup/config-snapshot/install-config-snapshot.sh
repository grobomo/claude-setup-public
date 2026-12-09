#!/bin/sh
# install-config-snapshot.sh v2
# Installs the daily snapshot of your Claude configs to a private GitHub repo
# of its own (e.g. OWNER/claude-setup-private; never the public project),
# runs it once, and shows the result.
#
# Usage:  sh install-config-snapshot.sh OWNER/REPO
#         Run as your normal user (not root). Asks for sudo only if your
#         personal systemd manager needs a restart.
#
# Steps: checks python3, gh login, and `systemctl --user` (repairs it by
# restarting user@UID.service if it does not answer); saves the repo name
# to ~/.config/claude-setup/snapshot.env; installs and enables the timer
# (daily); runs one snapshot now; prints the log.
# Safe to re-run. Undo:
#   systemctl --user disable --now save-personal-configs.timer
# All screen text fits a 38-character-wide phone screen.
set -eu

VER=v2
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
say() { for t in "$@"; do echo "$t"; done; }
fail() { box "PROBLEM:" "$@" "" "Screenshot this screen and" "send it to your server admin."; exit 1; }

REPO=${1:-}
case "$REPO" in */*) ;; *)
  box "HOW TO RUN THIS SCRIPT" "" "sh install-config-snapshot.sh \\" "  OWNER/REPO"; exit 2 ;;
esac
[ "$(id -u)" != 0 ] || fail "Run as your normal user," "not root (it uses sudo" "itself when needed)."

HERE=$(cd "$(dirname "$0")" && pwd)
NAME=save-personal-configs
GH=${GH_BIN:-$HOME/.local/bin/gh}
LOG=$HOME/.cache/claude-setup/config-snapshot.log

# --- checks ----------------------------------------------------
box "STEP 1 of 4: CHECKS"
command -v python3 >/dev/null 2>&1 || fail "python3 is not installed."
[ -x "$GH" ] || GH=$(command -v gh || true)
[ -n "$GH" ] || fail "GitHub CLI (gh) not found."
"$GH" auth status >/dev/null 2>&1 || fail "gh is not logged in." "Run: gh auth login"
say "python3 ok, gh logged in"

if ! systemctl --user show-environment >/dev/null 2>&1; then
  say "" "Your personal systemd manager" "does not answer. Restarting" "it (needs sudo; your login" "stays open)." ""
  sudo systemctl restart "user@$(id -u).service" || fail "Restart failed."
  sleep 2
  systemctl --user show-environment >/dev/null 2>&1 \
    || fail "systemd still does not answer" "after a restart."
  say "systemd manager restarted: ok"
else
  say "systemd manager: ok"
fi

# --- install ---------------------------------------------------
box "STEP 2 of 4: INSTALL TIMER"
mkdir -p "$HOME/.config/claude-setup" "$HOME/.config/systemd/user"
# A dedicated private repo (not the shared project): snapshots go to its
# server/ folder; local copy in ~/<repo name>/server (2026-12-07, #64).
{ echo "SNAPSHOT_REPO=$REPO"
  echo "SNAPSHOT_LOCAL_ROOT=$HOME/${REPO#*/}/server"
  echo "SNAPSHOT_REPO_PATH=server"
  echo "SNAPSHOT_CLIENT_ROOT=$HOME/${REPO#*/}/client"
  echo "SNAPSHOT_WIKI_ROOT=$HOME/${REPO#*/}/wiki"; } > "$HOME/.config/claude-setup/snapshot.env"
cp "$HERE/$NAME.service" "$HERE/$NAME.timer" "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now "$NAME.timer" >/dev/null 2>&1 || fail "Could not enable the timer."
say "timer enabled (daily)"

# --- run once --------------------------------------------------
box "STEP 3 of 4: FIRST SNAPSHOT"
systemctl --user start "$NAME.service" || true
tail -n 3 "$LOG" 2>/dev/null | cut -c21- || true

# --- result ----------------------------------------------------
box "STEP 4 of 4: RESULT" "" "Copy the lines between the" "scissors and send them to" "Claude:"
echo "---8<---"
echo "install-config-snapshot $VER"
echo "timer: $(systemctl --user is-enabled $NAME.timer 2>&1)"
echo "last run: $(systemctl --user show $NAME.service -p Result --value 2>&1)"
echo "log: $(tail -n 1 "$LOG" 2>/dev/null | cut -c21-80)"
echo "---8<---"
