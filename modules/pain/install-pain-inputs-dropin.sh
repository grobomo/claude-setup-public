#!/bin/sh
# install-pain-inputs-dropin.sh: root install of the pain-responder
# drop-in 50-pain-inputs.conf (#2367, part of #1728). The gsu step of
# wiki/queue/2367.steps.
#
# Usage (as root, a gsu-run plan line):
#   sh install-pain-inputs-dropin.sh          install, reload, restart
#   sh install-pain-inputs-dropin.sh --undo   remove, reload, restart
# Copies pain-responder-inputs.conf from its own folder to
# /etc/systemd/system/pain-responder.service.d/50-pain-inputs.conf
# (0644). A new name: never overwrites another drop-in. Safe to re-run.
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
DD=$R/etc/systemd/system/$U.d
F=$DD/50-pain-inputs.conf
if [ "$MODE" = --undo ]; then
  rm -f "$F"
  $SC daemon-reload
  $SC restart "$U"
  echo "Done: $F removed"
  exit 0
fi
[ -f "$HERE/pain-responder-inputs.conf" ] || { echo "Missing $HERE/pain-responder-inputs.conf" >&2; exit 1; }
mkdir -p "$DD"
install -m 0644 "$HERE/pain-responder-inputs.conf" "$F.tmp"
mv "$F.tmp" "$F"
$SC daemon-reload
$SC restart "$U"
$SC is-active "$U"
$SC show "$U" -p SupplementaryGroups -p Environment
echo "Done: $F installed"
