#!/bin/sh
# switch-claude-user.sh v1
# Moves Claude's background services (systemd user units) from the
# admin's account to Claude's own account, or back (plan
# wiki/plans/claude-user-migration.md, steps 4 and rollback).
# Run copy-claude-files-to-user.sh first.
#
# Usage (as root):  sh switch-claude-user.sh to-claude|back ADMIN [NAME]
#   to-claude  stop + disable ADMIN's units, end ADMIN's tmux "work"
#              session (the running Claude), enable + start NAME's.
#              Any unit not active afterwards -> automatic "back".
#   back       the reverse (rollback).
# UNITS (env) replaces the unit list below.
# Exit: 0 ok, 1 failed (after to-claude: rolled back), 2 usage.
set -u
UNITS=${UNITS:-"claude-work.timer claude-wake.timer secretary.timer
github-review.timer claude-usage-report.timer claude-code-verify.timer
claude-sudo-audit-post.path claude-sudo-audit-post.timer comms-app.service
post-security-digest.timer post-ssh-logins.timer render-private-wiki.timer
save-personal-configs.timer send-heartbeat.timer"}
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
MODE=${1:-}; ADMIN=${2:-}; NAME=${3:-claude}
case $MODE in to-claude|back) ;; *) MODE="" ;; esac
if [ -z "$MODE" ] || [ -z "$ADMIN" ]; then box "Usage (as root):" "sh switch-claude-user.sh" "  to-claude|back ADMIN [NAME]"; exit 2; fi
[ "$(id -u)" = 0 ] || { box "Needs root."; exit 2; }
for u in "$ADMIN" "$NAME"; do
  id "$u" >/dev/null 2>&1 || { box "No such account: $u"; exit 2; }
done
NH=$(getent passwd "$NAME" | cut -d: -f6)
if [ "$MODE" = to-claude ] && [ ! -d "$NH/claude-setup" ]; then
  box "No $NH/claude-setup:" "run copy-claude-files-to-user.sh first"; exit 1
fi

us() { u=$1; shift; systemctl --user -M "$u@" "$@"; }   # a user's own systemd
# move FROM TO: units off for FROM, on for TO; prints problems.
move() {
  from=$1; to=$2; bad=""
  loginctl enable-linger "$to" >/dev/null 2>&1 || true
  # shellcheck disable=SC2086
  us "$from" disable --now $UNITS >/dev/null 2>&1 || true
  runuser -u "$from" -- tmux kill-session -t work >/dev/null 2>&1 || true
  us "$to" daemon-reload >/dev/null 2>&1 || bad="$bad daemon-reload"
  for x in $UNITS; do
    us "$to" enable --now "$x" >/dev/null 2>&1 || bad="$bad $x(enable)"
  done
  us "$to" start claude-work.service >/dev/null 2>&1 || bad="$bad claude-work.service"
  for x in $UNITS; do
    [ "$(us "$to" is-active "$x" 2>/dev/null)" = active ] || bad="$bad $x"
    [ "$(us "$from" is-enabled "$x" 2>/dev/null)" = enabled ] && bad="$bad $x(still on for $from)"
  done
  echo "$bad"
}

if [ "$MODE" = to-claude ]; then FROM=$ADMIN; TO=$NAME; else FROM=$NAME; TO=$ADMIN; fi
echo "moving units: $FROM -> $TO"
bad=$(move "$FROM" "$TO")
if [ -z "$bad" ]; then
  box "OK: Claude's units run as $TO." "Rollback: sh switch-claude-user.sh $( [ "$MODE" = to-claude ] && echo back || echo to-claude) $ADMIN $NAME"
  exit 0
fi
if [ "$MODE" = to-claude ]; then
  echo "problems:$bad -> rolling back"
  bad2=$(move "$NAME" "$ADMIN")
  box "FAILED, rolled back to $ADMIN." "Problems:$bad" "Rollback problems:${bad2:- none}"
else
  box "FAILED moving back to $ADMIN." "Problems:$bad"
fi
exit 1
