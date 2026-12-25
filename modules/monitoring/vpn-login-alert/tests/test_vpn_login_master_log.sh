#!/bin/bash
# #2926: VPN login alerts write master-log lines. Fakes only.
D=$(cd "$(dirname "$0")/.." && pwd)
R=$(cd "$D/../../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      log: $(cat "$MASTER_LOG_DIR/master.jsonl" 2>/dev/null)"; fail=$((fail+1)); fi; }
printf '#!/bin/sh\n[ -e "$FAIL" ] && exit 1\nexit 0\n' > "$T/say"; chmod +x "$T/say"
A=AAAAAAAAaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa=
export SAY=$T/say FAIL=$T/fail SNAPSHOT=$T/snap NAMES=$T/names \
  STATE=$T/state.json ALERT_REPO=o/priv ALERT_ISSUE=3 TZ=UTC \
  MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
mkdir "$T/ml"
echo "$A phone1" > "$NAMES"
L=$MASTER_LOG_DIR/master.jsonl
now=$(date +%s)
P="python3 -I $D/post-vpn-logins.py"
printf '%s\t%s\n' "$A" $((now-7200)) > "$SNAPSHOT"; $P >/dev/null
printf '%s\t%s\n' "$A" $((now-10)) > "$SNAPSHOT"; $P >/dev/null; rc=$?
check "1 one new login: one login.vpn line, label only" '[ $rc -eq 0 ] && [ "$(grep -c "\"login.vpn\"" "$L")" = 1 ] && grep -q phone1 "$L" && ! grep -q "AAAAAAAA" "$L" && ! grep -Eq "[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+" "$L" && grep -q "\"level\": *1" "$L"'
: > "$L"
printf '%s\t%s\n' "$A" $((now+9000)) > "$SNAPSHOT"; touch "$FAIL"
$P >/dev/null 2>&1; rc=$?
check "2 failing poster: login.post_failed, exit 1, no login.vpn" '[ $rc -eq 1 ] && grep -q login.post_failed "$L" && ! grep -q "\"login.vpn\"" "$L"'
rm "$FAIL"
export MASTER_LOG_CMD=$T/nonexistent
$P >/dev/null 2>&1; rc=$?
check "3 missing master-log: exit code unchanged (0)" '[ $rc -eq 0 ]'
unset MASTER_LOG_CMD
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
