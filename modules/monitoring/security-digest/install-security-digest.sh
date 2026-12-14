#!/bin/sh
# install-security-digest.sh v1
# Once a day (07:00) posts a security summary to one issue in a
# PRIVATE GitHub repo (#7): SSH logins, failed attempts, password
# logins, sudo commands. An off-server copy: someone who gets root
# later cannot erase it. Read-only on the server (journal only).
#
# Usage:  sh install-security-digest.sh OWNER/PRIVATE-REPO
#         Run as your normal user. Safe to re-run.
# Needs: gh logged in; your user can read sshd's journal (groups wheel,
#   adm or systemd-journal; man journalctl).
# Undo:
#   systemctl --user disable --now post-security-digest.timer
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

REPO=${1:-}
case "$REPO" in */*) ;; *)
  box "HOW TO RUN THIS SCRIPT" "" "sh install-security-digest.sh \\" "  OWNER/PRIVATE-REPO"; exit 2 ;;
esac
[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
GH=${GH_BIN:-$HOME/.local/bin/gh}
[ -x "$GH" ] || GH=$(command -v gh || true)
[ -n "$GH" ] || fail "GitHub CLI (gh) not found."
"$GH" auth status >/dev/null 2>&1 || fail "gh is not logged in."
systemctl --user show-environment >/dev/null 2>&1 \
  || fail "systemctl --user does not" "answer (see config-snapshot" "installer for the repair)."
# The digest contains IP addresses and usernames: never to a public repo.
[ "$("$GH" api "repos/$REPO" --jq .private)" = true ] \
  || fail "$REPO is not private." "The digest holds IPs:" "use a PRIVATE repo."
[ -n "$(journalctl -u sshd -n 1 -q --no-pager 2>/dev/null)" ] \
  || fail "Cannot read sshd's journal." "Add your user to group" "systemd-journal (sudo)."

box "STEP 1 of 3: LABEL AND ISSUE"
"$GH" label create security-digest -R "$REPO" --force \
  -c 0E8A16 -d "Daily security summary" >/dev/null
N=$("$GH" api "repos/$REPO/issues?labels=security-digest&state=open&per_page=10" \
  --jq '[.[] | select(.author_association == "OWNER")][0].number // empty')
if [ -z "$N" ]; then
  TAG=$("$HERE/../../../tools/board" tag 2>/dev/null) || TAG="[L4]"  # #414
  U=$("$GH" issue create -R "$REPO" -l security-digest -t "Security digest" \
    -b "$TAG [claude] The server posts a security summary here every day at 07:00 (modules/monitoring/security-digest).")
  N=${U##*/}
fi
echo "digest issue: #$N"

box "STEP 2 of 3: TIMER"
mkdir -p "$HOME/.config/claude-setup" "$HOME/.config/systemd/user"
printf 'DIGEST_REPO=%s\nDIGEST_ISSUE=%s\n' "$REPO" "$N" \
  > "$HOME/.config/claude-setup/security-digest.env"
cp "$HERE/post-security-digest.service" "$HERE/post-security-digest.timer" \
  "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now post-security-digest.timer >/dev/null 2>&1 \
  || fail "Could not enable the timer."
echo "timer enabled (daily 07:00)"

box "STEP 3 of 3: FIRST DIGEST NOW"
systemctl --user start post-security-digest.service \
  || fail "First run failed:" "journalctl --user -u" "post-security-digest"
journalctl --user -u post-security-digest -n 1 -o cat --no-pager
echo "Check: a digest comment is on #$N now."
