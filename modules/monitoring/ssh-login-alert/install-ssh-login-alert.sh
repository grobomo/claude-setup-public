#!/bin/sh
# install-ssh-login-alert.sh v1
# Posts every successful SSH login to one issue in a PRIVATE GitHub
# repo, @mentioning you (#7). Phone push only if gh's token is NOT
# your own account (GitHub skips your own activity; README). No
# sshd or PAM change: it only reads the journal, so it can never block
# or break a login.
#
# Usage:  sh install-ssh-login-alert.sh OWNER/PRIVATE-REPO
#         Run as your normal user. Safe to re-run.
# Needs: gh logged in; your user can read sshd's journal (groups wheel,
#   adm or systemd-journal; man journalctl).
# Undo:
#   systemctl --user disable --now login-alerts.timer
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

REPO=${1:-}
case "$REPO" in */*) ;; *)
  box "HOW TO RUN THIS SCRIPT" "" "sh install-ssh-login-alert.sh \\" "  OWNER/PRIVATE-REPO"; exit 2 ;;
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
  || fail "$REPO is not private." "Login alerts hold IPs:" "use a PRIVATE repo."
[ -n "$(journalctl -u sshd -n 1 -q --no-pager 2>/dev/null)" ] \
  || fail "Cannot read sshd's journal." "Add your user to group" "systemd-journal (sudo)."

box "STEP 1 of 3: LABEL AND ISSUE"
"$GH" label create ssh-login -R "$REPO" --force \
  -c 5319E7 -d "Every successful SSH login" >/dev/null
N=$("$GH" api "repos/$REPO/issues?labels=ssh-login&state=open&per_page=10" \
  --jq '[.[] | select(.author_association == "OWNER")][0].number // empty')
if [ -z "$N" ]; then
  TAG=$("$HERE/../../../tools/board" tag 2>/dev/null) || TAG="[L4]"  # #414
  U=$("$GH" issue create -R "$REPO" -l ssh-login -t "SSH logins" \
    -b "$TAG [claude] The server comments here on every successful SSH login (modules/monitoring/ssh-login-alert).")
  N=${U##*/}
fi
echo "alert issue: #$N"

box "STEP 2 of 3: TIMER"
mkdir -p "$HOME/.config/claude-setup" "$HOME/.config/systemd/user"
printf 'ALERT_REPO=%s\nALERT_ISSUE=%s\n' "$REPO" "$N" \
  > "$HOME/.config/claude-setup/ssh-login-alert.env"
# #1862: one folded timer carries the SSH and the VPN post job.
cp "$HERE/login-alerts.service" "$HERE/login-alerts.timer" \
  "$HERE/login-alerts-failed.service" "$HOME/.config/systemd/user/"
systemctl --user disable --now post-ssh-logins.timer >/dev/null 2>&1 || true
rm -f "$HOME/.config/systemd/user/post-ssh-logins.service" \
  "$HOME/.config/systemd/user/post-ssh-logins.timer"
systemctl --user daemon-reload
systemctl --user enable --now login-alerts.timer >/dev/null 2>&1 \
  || fail "Could not enable the timer."
echo "timer enabled (every minute)"

box "STEP 3 of 3: FIRST RUN"
systemctl --user start login-alerts.service \
  || fail "First run failed:" "journalctl --user -u" "login-alerts"
journalctl --user -u login-alerts -n 1 -o cat --no-pager
echo "Test: log in by SSH; within ~1 min a comment appears on #$N."
