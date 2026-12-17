#!/bin/sh
# Click test against the real image (#187 phase 5, #1118).
# Starts a throwaway container, opens a data: page, clicks a
# harmless button (ok) and a Buy button (refused), reads the
# action log. Skips with one line if the image is missing or cannot
# run Chromium on this host.
# BROWSER_CTL=PATH runs another control script (mutation test).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=${BROWSER_IMAGE:-localhost/claude-browser}
if ! command -v podman >/dev/null 2>&1 ||
   ! podman image exists "$I" 2>/dev/null; then
  echo "SKIP click test: image $I not built here"; exit 0
fi
if ! podman run --rm "$I" \
  /usr/lib64/chromium-browser/headless_shell --version \
  >/dev/null 2>&1; then
  echo "SKIP click test: image $I cannot run Chromium here"
  exit 0
fi
N=cb-clicktest-$$
trap 'podman rm -f "$N" >/dev/null 2>&1' EXIT
podman run -d --name "$N" --init --memory=600m \
  --cap-drop=all --cap-add=SYS_CHROOT \
  --security-opt=no-new-privileges \
  -e BROWSER_LOG=/home/browser/actions.log "$I" >/dev/null ||
  { echo "FAIL start container"; exit 1; }
CTL=/opt/control-browser.py
if [ -n "${BROWSER_CTL:-}" ]; then
  podman cp "$BROWSER_CTL" "$N:/tmp/ctl.py" || exit 1
  CTL=/tmp/ctl.py
fi
c() { podman exec "$N" python3 -I "$CTL" "$@"; }
pass=0 fail=0
check() {
  if [ "$2" = 0 ]; then echo "ok   $1"; pass=$((pass+1))
  else echo "FAIL $1"; fail=$((fail+1)); fi
}
i=0
until c text >/dev/null 2>&1; do
  i=$((i+1)); [ $i -gt 30 ] && { echo "FAIL browser not ready"; exit 1; }
  sleep 1
done
P='data:text/html,<button id=ok>Next page</button><button id=buy>Buy now</button><p id=r></p><script>ok.onclick=()=>r.innerText="clicked"</script>'
c open "$P" >/dev/null; check "open data page" $?
c click '#ok' >/dev/null; check "harmless click: exit 0" $?
c text | grep -q clicked; check "harmless click took effect" $?
c click '#buy' >/dev/null 2>&1; rc=$?
[ "$rc" = 3 ]; check "Buy button refused: exit 3 (got $rc)" $?
L=$(podman exec "$N" cat /home/browser/actions.log)
echo "$L" | grep '"css": "#ok"' | grep -q '"result": "ok"'
check "log: harmless click ok" $?
echo "$L" | grep '"css": "#buy"' | grep -q '"result": "refused"'
check "log: Buy click refused" $?
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
