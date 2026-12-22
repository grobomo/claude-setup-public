#!/bin/sh
# install-pain-responder.sh: root install of the pain responder unit
# (#2145, part of #1728). The gsu step of
# wiki/howto/install-pain-responder.md (steps file wiki/queue/2145.steps, .draft until allowlisted).
#
# Usage (as root, a gsu-run plan line):
#   sh install-pain-responder.sh          install, enable, (re)start
#   sh install-pain-responder.sh --undo   stop, disable, remove unit
# Copies pain-responder.service.draft from its own folder to
# /etc/systemd/system/pain-responder.service (0644, root-owned, so the
# responder cannot edit its own unit), daemon-reload, enable and
# restart (restart also starts a stopped unit and applies a new copy).
# Safe to re-run. --undo keeps the state dir (the self-pain spool).
# Env (tests): ROOT (prefix for all paths), SYSTEMCTL.
set -eu
MODE=${1:-}
case $MODE in ""|--undo) ;; *) echo "Usage: $0 [--undo]" >&2; exit 2;; esac
if [ "$(id -u)" = 0 ]; then
  # gsu runs steps with env -i; never let test hooks redirect a root run (#1737).
  [ -z "${ROOT:-}${SYSTEMCTL:-}" ] || { echo "ROOT/SYSTEMCTL refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
R=${ROOT:-}
SC=${SYSTEMCTL:-systemctl}
HERE=$(cd "$(dirname "$0")" && pwd)
U=pain-responder.service
S=$R/etc/systemd/system
if [ "$MODE" = --undo ]; then
  if [ -e "$S/$U" ]; then $SC disable --now "$U"; fi
  rm -f "$S/$U"
  $SC daemon-reload
  echo "Done: $U removed (state dir kept)"
  exit 0
fi
[ -f "$HERE/$U.draft" ] || { echo "Missing $HERE/$U.draft" >&2; exit 1; }
mkdir -p "$S"
# Copy to a temp name, then rename: never a half-written unit.
install -m 0644 "$HERE/$U.draft" "$S/$U.tmp"
mv "$S/$U.tmp" "$S/$U"
$SC daemon-reload
$SC enable "$U"
$SC restart "$U"
echo "Done: $U installed, enabled and started"
