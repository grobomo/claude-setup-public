#!/bin/bash
# Tests for tools/check-manager-off-acceptance (#1681).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
C=${CHECK_TOOL:-$D/tools/check-manager-off-acceptance}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export CHECK_NOW=100000 STATE_DIR=$T/st
mkdir -p "$STATE_DIR"
GOOD='{"busy":{"w1":90},"since_merge_min":10,"p95_min":30,"merges_h":12,"startable":5,"free":1,"p0_no_startable_min":0,"error_min_h":0,"open_prs":8,"ci_min_per_merge":null,"batch_ratio":null,"manager_actions":null}'
# rows OVERRIDE_JSON: 5 rows in the last 2 h, each the good row + override
rows() { for t in 93000 95000 97000 99000 99900; do
  python3 -I -c '
import json, sys
r = json.loads(sys.argv[1]); r.update(json.loads(sys.argv[2])); r["t"] = int(sys.argv[3])
print(json.dumps(r))' "$GOOD" "$1" $t; done; }
F=$T/flow.jsonl
echo "92000 100000" >"$T/log"
run() { "$C" --hours 2 --flow-file "$F" --flag-log "$T/log" >"$T/out" 2>&1; }

rows '{}' >"$F"; run; rc=$?
[ $rc = 0 ] && ok "all met: exit 0" || no "all met: exit $rc"
grep -q "ci_min: no data" "$T/out" && ok "null metric: no data" || no "null metric"
grep -q "ci_min: missed" "$T/out" && no "null counted as miss" || ok "null is not a miss"

rows '{"merges_h":3}' >"$F"; run; rc=$?
[ $rc = 1 ] && grep -q "merges_h: missed" "$T/out" && ok "one miss: exit 1, named" || no "one miss rc=$rc"

rows '{}' >"$F"; echo "92000 96000" >"$T/log"; run; rc=$?
[ $rc = 1 ] && grep -q "flag: LAPSED" "$T/out" && ok "lapsed flag: exit 1" || no "lapsed rc=$rc"
printf '92000 96000\n96500 100000\n' >"$T/log"; run; rc=$?
[ $rc = 1 ] && ok "gap in middle: exit 1" || no "gap rc=$rc"

echo "92000 100000" >"$T/log"; run
awk 'length>38' "$T/out" | grep -q . && no "line over 38 cols" || ok "lines <= 38 cols"
"$C" >/dev/null 2>&1; [ $? = 2 ] && ok "no --hours: exit 2" || no "usage exit"
exit $fail
