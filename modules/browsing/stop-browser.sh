#!/bin/sh
# Kill switch for the #187 browser: stop the container now and
# remove it and lock it, so nothing restarts it until the user says so
# (start-browser.sh --unlock).
set -eu
N=${BROWSER_NAME:-claude-browser}
S=${BROWSER_STATE:-$HOME/.local/state/claude-setup/browser}
mkdir -p "$S" && chmod 700 "$S"
date -u +%FT%TZ > "$S/locked"
podman stop -t 5 "$N" >/dev/null 2>&1 || :
# A stopped container still pins its image (#750): remove it.
podman rm -f "$N" >/dev/null 2>&1 || :
podman ps -a --filter "name=^$N\$" --format '{{.Names}} {{.Status}}'
echo "locked: $S/locked"
