#!/bin/sh
# install-vpn-login-alert.sh v1
# User part of the VPN login alert (#169): posts each WireGuard
# peer's first handshake, or one after more than 1 h, to an issue
# in a PRIVATE repo, @mentioning you. Reads the snapshot that the
# root timer wg-handshakes-snapshot writes (README, "Root part");
# it never touches WireGuard itself.
#
# Usage:  sh install-vpn-login-alert.sh OWNER/PRIVATE-REPO
#         Run as your normal user. Safe to re-run.
# Needs: gh logged in; the root part installed (README), so
#   /run/wg-handshakes/latest exists and your group can read it.
# Undo:
#   systemctl --user disable --now login-alerts.timer
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

REPO=${1:-}
case "$REPO" in */*) ;; *)
  box "HOW TO RUN THIS SCRIPT" "" "sh install-vpn-login-alert.sh \\" "  OWNER/PRIVATE-REPO"; exit 2 ;;
esac
[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
GH=${GH_BIN:-$HOME/.local/bin/gh}
[ -x "$GH" ] || GH=$(command -v gh || true)
[ -n "$GH" ] || fail "GitHub CLI (gh) not found."
"$GH" auth status >/dev/null 2>&1 || fail "gh is not logged in."
systemctl --user show-environment >/dev/null 2>&1 \
  || fail "systemctl --user does not" "answer (see config-snapshot" "installer for the repair)."
# Alerts contain IP addresses and usernames: never to a public repo.
[ "$("$GH" api "repos/$REPO" --jq .private)" = true ] \
  || fail "$REPO is not private." "Alerts name your devices:" "use a PRIVATE repo."
SNAP=${SNAPSHOT:-/run/wg-handshakes/latest}
[ -r "$SNAP" ] || fail "Cannot read $SNAP." "Install the root part" "first (README)."

box "STEP 1 of 3: LABEL AND ISSUE"
"$GH" label create vpn-login -R "$REPO" --force \
  -c 5319E7 -d "Every WireGuard (VPN) login" >/dev/null
N=$("$GH" api "repos/$REPO/issues?labels=vpn-login&state=open&per_page=10" \
  --jq '[.[] | select(.author_association == "OWNER")][0].number // empty')
if [ -z "$N" ]; then
  TAG=$("$HERE/../../../tools/board" tag 2>/dev/null) || TAG="[L4]"  # #414
  U=$("$GH" issue create -R "$REPO" -l vpn-login -t "VPN logins" \
    -b "$TAG [claude] The server comments here when a VPN peer connects (first handshake, or back after 1 h) (modules/monitoring/vpn-login-alert).")
  N=${U##*/}
fi
echo "alert issue: #$N"

box "STEP 2 of 3: TIMER"
mkdir -p "$HOME/.config/claude-setup" "$HOME/.config/systemd/user"
printf 'ALERT_REPO=%s\nALERT_ISSUE=%s\n' "$REPO" "$N" \
  > "$HOME/.config/claude-setup/vpn-login-alert.env"
# #1862: one folded timer (files live in the ssh-login-alert module)
# carries the SSH and the VPN post job.
F=$HERE/../ssh-login-alert
cp "$F/login-alerts.service" "$F/login-alerts.timer" \
  "$F/login-alerts-failed.service" "$HOME/.config/systemd/user/"
systemctl --user disable --now post-vpn-logins.timer >/dev/null 2>&1 || true
rm -f "$HOME/.config/systemd/user/post-vpn-logins.service" \
  "$HOME/.config/systemd/user/post-vpn-logins.timer"
systemctl --user daemon-reload
systemctl --user enable --now login-alerts.timer >/dev/null 2>&1 \
  || fail "Could not enable the timer."
echo "timer enabled (every minute)"

box "STEP 3 of 3: FIRST RUN"
systemctl --user start login-alerts.service \
  || fail "First run failed:" "journalctl --user -u" "login-alerts"
journalctl --user -u login-alerts -n 1 -o cat --no-pager
NAMES=$HOME/.config/claude-setup/vpn-peer-names
[ -f "$NAMES" ] || printf '# PUBLIC_KEY NAME (one per line)\n' > "$NAMES"
echo "Name your devices in: $NAMES"
echo "Test: turn the VPN off for 1 h,"
echo "then on: within ~1 min a comment"
echo "appears on #$N."
