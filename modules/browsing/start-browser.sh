#!/bin/sh
# Start the #187 browser container.
# Usage: start-browser.sh [--unlock]
# Refuses while stop-browser.sh's lock exists; --unlock removes
# it (only on the user's say-so).
# --init: a tiny init is PID 1, so SIGTERM reaches Chromium and
# stop-browser.sh takes under a second.
# Sandbox: cap-drop all + SYS_CHROOT (Chromium's own sandbox
# needs it; tested in wiki/plans/online-browsing.md).
set -eu
N=${BROWSER_NAME:-claude-browser}
I=${BROWSER_IMAGE:-localhost/claude-browser}
S=${BROWSER_STATE:-$HOME/.local/state/claude-setup/browser}
# Live view (#187): the container writes frames here, comms-app
# /live shows them. :U gives it to the container user; it keeps
# the mode, so 755 lets this user read (not write) it.
L=$S/live
if [ "${1:-}" = --unlock ]; then
  rm -f "$S/locked"
elif [ -n "${1:-}" ]; then
  echo "usage: start-browser.sh [--unlock]" >&2; exit 2
fi
if [ -e "$S/locked" ]; then
  echo "locked since $(cat "$S/locked") by stop-browser.sh;" \
    "start with --unlock only on the user's say-so" >&2
  exit 3
fi
podman rm -f "$N" >/dev/null 2>&1 || :
mkdir -p "$S" "$(dirname "$L")"
[ -d "$L" ] || mkdir -m 755 "$L"
podman run -d --name "$N" --init \
  --shm-size=256m --memory=600m \
  -v claude-browser-profile:/home/browser/profile \
  -v claude-browser-log:/home/browser/log \
  -v "$L":/home/browser/live:Z,U \
  -e BROWSER_LOG=/home/browser/log/actions.log \
  -e BROWSER_LIVE_DIR=/home/browser/live \
  --cap-drop=all --cap-add=SYS_CHROOT \
  --security-opt=no-new-privileges "$I" >/dev/null
podman exec -d "$N" python3 -I /opt/control-browser.py \
  live /home/browser/live
echo "$N started (live view: $L)"
