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
# #1033: CI's Chrome draws the app in Liberation Sans (probe 435.7 px);
# this image has Noto Sans (458.8), so text wrapped differently and
# CI-only layout FAILs. Use the shipped Liberation Sans here. Local
# only: CI never runs this script, so CI's own font stays untouched.
cat > "$P/fonts.conf" <<EOF
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <include ignore_missing="yes">/etc/fonts/fonts.conf</include>
  <dir>$H/fonts</dir>
  <cachedir>$P/fc-cache</cachedir>
  <alias binding="strong"><family>sans-serif</family>
    <prefer><family>Liberation Sans</family></prefer></alias>
  <alias binding="strong"><family>Arial</family>
    <prefer><family>Liberation Sans</family></prefer></alias>
</fontconfig>
EOF
export FONTCONFIG_FILE="$P/fonts.conf"
# CHROME_ARGS (#4094): extra flags; the no-exec fallback of
# tools/check-comms-app-browser runs as root in a user namespace,
# where Chromium refuses to start without --no-sandbox.
# shellcheck disable=SC2086  # a flag list on purpose
${CHROME:-/usr/lib64/chromium-browser/headless_shell} ${CHROME_ARGS:-} \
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
