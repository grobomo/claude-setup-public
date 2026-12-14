#!/bin/sh
# install-token-inventory.sh v1
# Every 6 h: check the credential inventory (files, modes, expiry,
# logins) and post to one issue in a PRIVATE repo when the problem
# list changes. Runs without Claude, so it still reports when
# Claude's own login has expired.
#
# Usage:  sh install-token-inventory.sh OWNER/PRIVATE-REPO
#         Run as your normal user. Safe to re-run.
# Needs:  gh logged in; an inventory file (README, "First time").
# Undo:
#   systemctl --user disable --now check-token-inventory.timer
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

REPO=${1:-}
case "$REPO" in */*) ;; *)
  box "HOW TO RUN THIS SCRIPT" "" "sh install-token-inventory.sh \\" "  OWNER/PRIVATE-REPO"; exit 2 ;;
esac
[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
GH=${GH_BIN:-$HOME/.local/bin/gh}
[ -x "$GH" ] || GH=$(command -v gh || true)
[ -n "$GH" ] || fail "GitHub CLI (gh) not found."
"$GH" auth status >/dev/null 2>&1 || fail "gh is not logged in."
INV=${TOKEN_INVENTORY:-$HOME/claude-setup-private/wiki/token-inventory.md}
[ -f "$INV" ] || fail "No inventory at" "$INV" "(README: First time)."
# Posts name credential files: never to a public repo.
[ "$("$GH" api "repos/$REPO" --jq .private)" = true ] \
  || fail "$REPO is not private."

box "STEP 1 of 3: LABEL AND ISSUE"
"$GH" label create token-alert -R "$REPO" --force \
  --color B60205 --description "credential check" >/dev/null
N=$("$GH" issue list -R "$REPO" --label token-alert --state open \
  --json number --jq '.[0].number // empty')
if [ -z "$N" ]; then
  TAG=$("$HERE/../../../tools/board" tag 2>/dev/null) || TAG="[L4]"  # #414
  U=$("$GH" issue create -R "$REPO" --label token-alert \
    --title "Token alerts" \
    --body "$TAG Credential check posts here when its problem list changes (modules/monitoring/token-inventory).")
  N=${U##*/}
fi
echo " issue #$N"

box "STEP 2 of 3: CONFIG AND UNITS"
C=$HOME/.config/claude-setup; mkdir -p "$C"
printf 'TOKEN_ALERT_TARGET=%s#%s\n' "$REPO" "$N" > "$C/token-inventory.env"
U=$HOME/.config/systemd/user; mkdir -p "$U"
cp "$HERE/check-token-inventory.service" "$HERE/check-token-inventory.timer" "$U/"
systemctl --user daemon-reload
systemctl --user enable --now check-token-inventory.timer >/dev/null

box "STEP 3 of 3: FIRST RUN"
systemctl --user start check-token-inventory.service || true
systemctl --user list-timers check-token-inventory.timer --no-pager | head -2
journalctl --user -u check-token-inventory -n 5 --no-pager -o cat
box "DONE. Check the issue for a" "\"Token check\" comment."
