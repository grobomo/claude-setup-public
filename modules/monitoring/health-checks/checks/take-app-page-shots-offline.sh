#!/bin/sh
# take-app-page-shots-offline.sh sample DIR (#549, decision 0067):
# one 390x844 PNG per todo app page of a SAMPLE-DATA copy of the
# app, taken in a throwaway, offline container of the #187 browser
# image. The SHOT contract of check-app-pages.sh: `SHOT URL DIR`
# leaves PNGs in DIR; the last output line says what happened.
# URL must be "sample": never the live app (it has a login, 0067).
# Inside (--network=none, 600 MB cap, repo copy read-only):
# comms-app/tests/take-screenshots.sh starts the app on loopback
# with fake data, then capture-pages-over-cdp.py drives Chromium.
# Exit 0 ok (last line: pages, peak RAM, seconds), 2 error,
# 3 skipped: no image, or MemAvailable under APP_PAGES_MIN_MB
# (default 800: the #187 browser may hold 600 MB too).
# Env/test hooks: PODMAN, APP_PAGES_IMAGE, APP_PAGES_MIN_MB,
# MEMINFO (default /proc/meminfo).
set -u
[ $# = 2 ] || { echo "usage: $0 sample DIR"; exit 2; }
[ "$1" = sample ] || {
  echo "URL must be 'sample' (never the live app, 0067)"; exit 2; }
out=$(cd "$2" && pwd) || { echo "no dir: $2"; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../../.." && pwd)
pm=${PODMAN:-podman}
img=${APP_PAGES_IMAGE:-localhost/claude-browser}
min=${APP_PAGES_MIN_MB:-800}
if ! $pm image exists "$img" 2>/dev/null; then
  echo "skipped: no image $img (see modules/browsing/README.md)"
  exit 3
fi
mb=$(awk '/^MemAvailable:/ {print int($2 / 1024)}' \
  "${MEMINFO:-/proc/meminfo}" 2>/dev/null)
if [ "${mb:-0}" -lt "$min" ]; then
  echo "skipped: MemAvailable ${mb:-?} MB < $min MB"; exit 3
fi
# A throwaway copy of the repo (no .git): :Z relabels only the
# copy for SELinux, never the live clone.
src=$(mktemp -d) || exit 2
trap 'rm -rf "$src"' EXIT INT TERM
(cd "$root" && tar --exclude=.git --exclude=__pycache__ -cf - .) |
  (cd "$src" && tar -xf -) || { echo "repo copy failed"; exit 2; }
cap=/src/modules/monitoring/health-checks/checks/capture-pages-over-cdp.py
t0=$(date +%s)
# keep-id: files in DIR belong to this user, so the check can
# read and delete them. HOME=/tmp: that user has no home inside.
# No --init: bash is PID 1 and the scripts stop their own
# children; --init failed here ("/run/podman-init: No such file").
# --user (#864): the image's USER "browser" (uid 1000) beats keep-id,
# so without it /out is not writable: "[Errno 13] Permission denied".
# --log-driver=none (#1347): the journald driver copies the container's
# stderr into the user journal at priority err (container name
# interesting_*), 55 "errors" per day. The output is captured below.
$pm run --rm --log-driver=none --network=none --memory=600m --shm-size=256m \
  --cap-drop=all --cap-add=SYS_CHROOT \
  --security-opt=no-new-privileges --userns=keep-id \
  --user "$(id -u):$(id -g)" \
  -v "$src":/src:ro,Z -v "$out":/out:Z -e HOME=/tmp \
  -e SHOTS_CMD="python3 -I $cap" \
  "$img" bash /src/modules/comms-app/tests/take-screenshots.sh /out \
  > "$src/.run.log" 2>&1
rc=$?
s=$(( $(date +%s) - t0 ))
# The shot line, not the server log that follows a failure.
last=$(grep -E '^(screenshot failed|[0-9]+ pages)' "$src/.run.log" |
  tail -n 1)
[ -n "$last" ] || last=$(tail -n 1 "$src/.run.log")
if [ "$rc" = 0 ]; then
  echo "$last, $s s"; exit 0
fi
echo "container rc $rc after $s s: ${last:-no output}"; exit 2
