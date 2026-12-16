#!/bin/sh
# Kill switch for the #187 browser: stop the container now and
# remove it and lock it, so nothing restarts it until the user says so
# (start-browser.sh --unlock).
set -eu
N=${BROWSER_NAME:-claude-browser}
S=${BROWSER_STATE:-$HOME/.local/state/claude-setup/browser}
mkdir -p "$S" && chmod 700 "$S"
date -u +%FT%TZ > "$S/locked"
# Copy the action log to the host first (#892), while the container
# still exists. Never blocks the kill switch.
D=$(cd "$(dirname "$0")" && pwd)
timeout 10 sh "$D/forward-browser-log.sh" >&2 || :
podman stop -t 5 "$N" >/dev/null 2>&1 || :
# A stopped container still pins its image (#750): remove it.
podman rm -f "$N" >/dev/null 2>&1 || :
podman ps -a --filter "name=^$N\$" --format '{{.Names}} {{.Status}}'
echo "locked: $S/locked"
