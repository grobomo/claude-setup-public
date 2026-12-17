#!/bin/sh
# run-in-browser-image.sh BASE_URL OUT_DIR (#670): INSIDE the #187
# browser image (tools/check-comms-app-browser). Starts headless
# Chromium, then runs take-screenshots.py (Playwright, from the
# read-only /pw site-packages) against it over the DevTools port.
# This is the SHOTS_CMD of take-screenshots.sh. Exit = its exit.
# SHOTS_PY (#1044, --run): another script, same args.
set -u
H=$(cd "$(dirname "$0")" && pwd)
cd /tmp || exit 2
P=$(mktemp -d)  # Chromium profile, removed at exit (#1016)
${CHROME:-/usr/lib64/chromium-browser/headless_shell} \
  --remote-debugging-port=9222 --user-data-dir="$P" \
  --no-first-run about:blank >/dev/null 2>&1 &
c=$!
trap 'kill $c 2>/dev/null; wait $c 2>/dev/null; rm -rf "$P"' EXIT INT TERM
for _ in $(seq 40); do
  curl -s -o /dev/null http://127.0.0.1:9222/json/version && break
  sleep 0.5
done
PW_CDP_URL=http://127.0.0.1:9222 PYTHONPATH=${PW_SITE:-/pw} \
  python3 -B "${SHOTS_PY:-$H/take-screenshots.py}" "$1" "$2"
