#!/bin/sh
# Tests for start/stop-browser.sh (#187) with a fake podman.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
cat > "$T/bin/podman" <<'X'
#!/bin/sh
echo "$*" >> "$PODLOG"
X
chmod 755 "$T/bin/podman"
export PATH="$T/bin:$PATH" PODLOG="$T/pod.log" BROWSER_STATE="$T/s"
pass=0 fail=0
check() {
  if [ "$2" = 0 ]; then echo "ok   $1"; pass=$((pass+1))
  else echo "FAIL $1"; fail=$((fail+1)); fi
}
sh "$D/start-browser.sh" >/dev/null
grep -q -- 'run -d .*--init.*--cap-drop=all --cap-add=SYS_CHROOT' \
  "$PODLOG" && grep -q no-new-privileges "$PODLOG"
check "start: --init, cap-drop all, no-new-privileges" $?
grep -q -- '-v .*/s/live:/home/browser/live:Z,U' "$PODLOG" &&
  grep -q '^exec -d claude-browser .*control-browser.py live' \
  "$PODLOG" && [ "$(stat -c %a "$T/s/live")" = 755 ]
check "start: live dir 755, mounted :Z,U, live action" $?
: > "$PODLOG"
sh "$D/stop-browser.sh" >/dev/null
grep -q '^stop -t 5 claude-browser' "$PODLOG" && [ -e "$T/s/locked" ]
check "stop: stops and locks" $?
[ "$(grep -n '^stop ' "$PODLOG" | cut -d: -f1)" -lt \
  "$(grep -n '^rm -f claude-browser$' "$PODLOG" | cut -d: -f1)" ]
check "stop: removes container after stop (#750)" $?
: > "$PODLOG"
sh "$D/start-browser.sh" 2>/dev/null; rc=$?
[ "$rc" = 3 ] && ! grep -q '^run' "$PODLOG"
check "start while locked -> 3, no run" $?
sh "$D/start-browser.sh" --unlock >/dev/null
[ ! -e "$T/s/locked" ] && grep -q '^run' "$PODLOG"
check "start --unlock runs" $?
sh "$D/start-browser.sh" --bogus 2>/dev/null; rc=$?
[ "$rc" = 2 ]; check "bad arg -> 2" $?
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
