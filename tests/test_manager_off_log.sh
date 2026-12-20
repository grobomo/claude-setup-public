#!/bin/bash
# shellcheck disable=SC2015  # ok() never fails
# tools/manager-off writes manager-off.log spans (#1714).
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T
MO="$R/tools/manager-off"
F=$T/MANAGER-OFF; L=$T/manager-off.log
fail=0
ok() { echo "PASS: $1"; }
no() { echo "FAIL: $1"; fail=1; }
lines() { [ -f "$L" ] && wc -l < "$L" || echo 0; }

# 1. arm then off writes one line
"$MO" 10 >/dev/null
touch -d @$(( $(date +%s) - 300 )) "$F"
"$MO" --clear >/dev/null
read -r a b < "$L"
now=$(date +%s)
[ "$(lines)" = 1 ] && [ $((now-a-300)) -le 5 ] \
  && [ $((now-b)) -le 5 ] && [ ! -e "$F" ] \
  && ok "arm+off: one line" || no "arm+off: $(cat "$L")"
"$MO" --clear >/dev/null
[ "$(lines)" = 1 ] && ok "second off: no line" \
  || no "second off wrote a line"

# 2. re-arm logs the old span and starts a new one
rm -f "$L"
"$MO" 240 >/dev/null
old=$(( $(date +%s) - 3*3600 ))
touch -d @$old "$F"
"$MO" 240 >/dev/null
read -r a b < "$L"
now=$(date +%s)
[ "$(lines)" = 1 ] && [ "$a" = "$old" ] && [ $((now-b)) -le 5 ] \
  && [ -e "$F" ] && [ $(( $(stat -c %Y "$F") - now )) -ge -5 ] \
  && ok "re-arm: old span logged, new flag" \
  || no "re-arm: $(cat "$L")"

# 3. checker reports covered across the re-arm
echo "{\"t\": $now}" > "$T/flow.jsonl"
out=$(CHECK_NOW=$now "$R/tools/check-manager-off-acceptance" \
  --hours 2.5 --flow-file "$T/flow.jsonl" 2>&1)
echo "$out" | grep -q '^flag: on all window' \
  && ok "check: covered across re-arm" || no "check: $out"
# control: without the log the same window is LAPSED
mv "$L" "$L.x"
out=$(CHECK_NOW=$now "$R/tools/check-manager-off-acceptance" \
  --hours 2.5 --flow-file "$T/flow.jsonl" 2>&1)
echo "$out" | grep -q '^flag: LAPSED' \
  && ok "control: no log = LAPSED" || no "control: $out"
mv "$L.x" "$L"

# 4. expired flag found on the next call: logged once
rm -f "$L"
s=$(( $(date +%s) - 7200 )); e=$(( s + 3600 ))
echo "$e" > "$F"; touch -d @$s "$F"
"$MO" --status >/dev/null
[ "$(cat "$L")" = "$s $e" ] && [ ! -e "$F" ] \
  && ok "expired: span logged" || no "expired: $(cat "$L")"
"$MO" --status >/dev/null
[ "$(lines)" = 1 ] && ok "expired: second call no line" \
  || no "expired: logged twice"

exit $fail
