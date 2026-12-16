#!/bin/sh
# Tests for forward-browser-log.sh and its use in stop-browser.sh (#892)
# with a fake podman. The fake "volume" is the file $T/vol/actions.log.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir "$T/bin" "$T/vol"
cat > "$T/bin/podman" <<'X'
#!/bin/sh
echo "$*" >> "$PODLOG"
case "$1" in
  container) [ -z "${NOCONTAINER:-}" ] ;;
  unshare) shift; "$@" ;;
  volume) echo "$VOL" ;;
esac
X
chmod 755 "$T/bin/podman"
export PATH="$T/bin:$PATH" PODLOG="$T/pod.log" VOL="$T/vol"
export FORWARD_STATE="$T/h" BROWSER_STATE="$T/s"
F=$T/h/browser-actions.jsonl
L=$T/vol/actions.log
pass=0 fail=0
check() {
  if [ "$2" = 0 ]; then echo "ok   $1"; pass=$((pass+1))
  else echo "FAIL $1"; fail=$((fail+1)); fi
}
run() { sh "$D/forward-browser-log.sh" "$@" >"$T/out" 2>&1; }

printf '%s\n' '{"a":1,"text":"***"}' '{"a":2}' > "$L"
run; rc=$?
[ $rc = 0 ] && cmp -s "$L" "$F"
check "1 new lines copied" $?
[ "$(stat -c %a "$F")" = 600 ]; check "2 host copy mode 600" $?
run; rc=$?
[ $rc = 0 ] && cmp -s "$L" "$F"
check "3 re-run copies nothing" $?
printf '%s\n' '{"a":3}' >> "$L"
printf '{"a":4' >> "$L"
run; rc=$?
[ $rc = 0 ] && [ "$(wc -l < "$F")" = 3 ] && ! grep -q '"a":4' "$F"
check "4 only new complete lines; partial line waits" $?
printf '}\n' >> "$L"
run
cmp -s "$L" "$F"; check "5 partial line copied once finished" $?
grep -q '"text":"\*\*\*"' "$F"; check "6 masked text kept as is" $?
cp "$F" "$T/good"
head -c 10 "$L" > "$T/short"; cp "$T/short" "$L"
run; rc=$?
[ $rc = 1 ] && [ -s "$T/h/browser-log-tamper" ] && cmp -s "$T/good" "$F"
check "7 truncated log: alarm, host copy kept" $?
run; rc=$?
[ $rc = 1 ] && [ "$(wc -l < "$T/h/browser-log-tamper")" = 1 ]
check "8 alarm stays one line, exit 1" $?
sh "$D/../monitoring/health-checks/checks/check-browser-log-tamper.sh" >/dev/null
[ $? = 1 ]; check "9 health check fails while alarmed" $?
run --accept; rc=$?
[ $rc = 0 ] && [ ! -e "$T/h/browser-log-tamper" ]
sh "$D/../monitoring/health-checks/checks/check-browser-log-tamper.sh"
check "10 --accept clears alarm; health check ok" $?

# rewritten (same length, one byte changed)
rm -rf "$T/h"; printf '%s\n' '{"a":1}' '{"a":2}' > "$L"; run
printf '%s\n' '{"a":9}' '{"a":2}' > "$L"; printf '%s\n' '{"a":3}' >> "$L"
cp "$F" "$T/good"
run; rc=$?
[ $rc = 1 ] && [ -e "$T/h/browser-log-tamper" ] && cmp -s "$T/good" "$F"
check "11 rewritten prefix: alarm, host copy kept" $?
printf '%s\n' '{"a":7}' >> "$L"; run
cmp -s "$T/good" "$F"; check "12 nothing copied while alarmed" $?

# no container: quiet, no read
rm -rf "$T/h"; : > "$PODLOG"
NOCONTAINER=1 run; rc=$?
[ $rc = 0 ] && ! grep -q '^unshare' "$PODLOG" && [ ! -e "$F" ]
check "13 no container: nothing to do" $?
sh "$D/forward-browser-log.sh" --bogus 2>/dev/null; [ $? = 2 ]
check "14 bad arg -> 2" $?

# stop-browser forwards first
rm -rf "$T/h"; : > "$PODLOG"
printf '%s\n' '{"a":1}' > "$L"
sh "$D/stop-browser.sh" >/dev/null 2>&1
cmp -s "$L" "$F" &&
  [ "$(grep -n '^unshare' "$PODLOG" | head -1 | cut -d: -f1)" -lt \
    "$(grep -n '^stop ' "$PODLOG" | cut -d: -f1)" ]
check "15 stop-browser forwards before stopping" $?
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
