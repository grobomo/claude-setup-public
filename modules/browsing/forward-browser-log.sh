#!/bin/sh
# Copy the browser's action log to the host, so a compromised
# browser cannot hide what it did (#892).
# Usage: forward-browser-log.sh [--accept]
# Reads the log volume from the HOST (podman unshare + the
# volume's own directory), never through the container: a
# compromised container cannot fake what the host reads, and it
# needs no new rights (the user's own user namespace, like
# podman exec). Appends only the new complete lines, byte for
# byte (no re-parse, so typed text stays masked), to
# $H/browser-actions.jsonl (mode 600). State: "OFFSET SHA256" of
# the prefix already copied.
# Tamper (volume file shorter than OFFSET, or its first OFFSET
# bytes changed): write $H/browser-log-tamper, keep the host copy,
# exit 1, copy nothing more. The health check browser-log-tamper
# turns that file into one P1 card. --accept (the user's say-so)
# clears the alarm and starts a new baseline: the whole current
# log is appended again after the old copy.
# Exit 0 ok or no container, 1 tamper, 2 usage, 3 cannot read.
set -eu
N=${BROWSER_NAME:-claude-browser}
V=${BROWSER_LOG_VOLUME:-claude-browser-log}
H=${FORWARD_STATE:-$HOME/.local/state/claude-setup}
F=$H/browser-actions.jsonl
S=$H/browser-forward.state
A=$H/browser-log-tamper
umask 077
mkdir -p "$H"
if [ "${1:-}" = --accept ]; then
  rm -f "$A" "$S"; echo "tamper alarm cleared; new baseline"; exit 0
elif [ -n "${1:-}" ]; then
  echo "usage: forward-browser-log.sh [--accept]" >&2; exit 2
fi
exec 9>"$H/.forward.lock"
flock 9
# Once raised, keep the alarm and the copy as they are.
[ ! -e "$A" ] || { cat "$A"; exit 1; }
podman container exists "$N" 2>/dev/null || exit 0
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
off=0 hash=
[ ! -f "$S" ] || read -r off hash < "$S"
# shellcheck disable=SC2016  # expanded by the inner sh
if ! podman unshare sh -c 'p=$(podman volume inspect \
  -f "{{.Mountpoint}}" "$1") && if [ -f "$p/actions.log" ]; then \
  cat "$p/actions.log"; fi' sh "$V" > "$T/log" 2>/dev/null; then
  echo "cannot read volume $V" >&2; exit 3
fi
tamper() {
  echo "$(date -u +%FT%TZ) browser action log tampered: $1;" \
    "host copy kept ($F)" | tee "$A"
  exit 1
}
size=$(wc -c < "$T/log")
[ "$size" -ge "$off" ] || tamper "log is $size bytes, $off were copied"
if [ "$off" -gt 0 ]; then
  h=$(head -c "$off" "$T/log" | sha256sum | cut -d' ' -f1)
  [ "$h" = "$hash" ] || tamper "first $off bytes changed"
fi
tail -c +$((off + 1)) "$T/log" > "$T/new"
n=$(wc -c < "$T/new")
# A line still being written is copied next time.
if [ "$n" -gt 0 ] && [ "$(tail -c1 "$T/new" | wc -l)" = 0 ]; then
  n=$((n - $(tail -n1 "$T/new" | wc -c)))
fi
[ "$n" -gt 0 ] || exit 0
head -c "$n" "$T/new" >> "$F"
off=$((off + n))
hash=$(head -c "$off" "$T/log" | sha256sum | cut -d' ' -f1)
echo "$off $hash" > "$S.tmp"
mv "$S.tmp" "$S"
