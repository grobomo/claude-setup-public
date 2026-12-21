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
GOOD='{"busy":{"w1":90},"since_merge_min":10,"p95_min":30,"merges_h":12,"merges_h_4h":9,"startable":5,"free":1,"p0_no_startable_min":0,"error_min_h":0,"open_prs":8,"ci_min_per_merge":10,"batch_ratio":1,"manager_actions":0,"claims_p95_s":5}'
# rows OVERRIDE_JSON: 5 rows in the last 2 h, each the good row + override
rows() { for t in 93000 95000 97000 99000 99900; do
  python3 -I -c '
import json, sys
r = json.loads(sys.argv[1]); r.update(json.loads(sys.argv[2])); r["t"] = int(sys.argv[3])
print(json.dumps(r))' "$GOOD" "$1" $t; done; }
F=$T/flow.jsonl
echo "92000 100000" >"$T/log"
run() { "$C" --hours 2 --flow-file "$F" --flag-log "$T/log" "$@" >"$T/out" 2>&1; }

rows '{}' >"$F"; run; rc=$?
[ $rc = 0 ] && ok "all met: exit 0" || no "all met: exit $rc"

rows '{"ci_min_per_merge":null}' >"$F"; run; rc=$?
[ $rc = 1 ] && grep -q "ci_min: no data" "$T/out" && ok "no data: exit 1, named" || no "no data rc=$rc"
grep -q "ci_min: missed" "$T/out" && no "null counted as miss" || ok "null is not a miss"
run --allow-no-data ci_min; rc=$?
[ $rc = 0 ] && grep -q "ci_min: no data (exempt)" "$T/out" && ok "exempt: exit 0, exempt line" || no "exempt rc=$rc"
run --allow-no-data batches; rc=$?
[ $rc = 1 ] && ok "other name exempts nothing" || no "other name rc=$rc"

rows '{"merges_h_4h":3}' >"$F"; run; rc=$?
[ $rc = 1 ] && grep -q "merges_h: missed" "$T/out" && ok "one miss: exit 1, named" || no "one miss rc=$rc"

rows '{}' >"$F"; echo "92000 96000" >"$T/log"; run; rc=$?
[ $rc = 1 ] && grep -q "flag: LAPSED" "$T/out" && ok "lapsed flag: exit 1" || no "lapsed rc=$rc"
printf '92000 96000\n96500 100000\n' >"$T/log"; run; rc=$?
[ $rc = 1 ] && ok "gap in middle: exit 1" || no "gap rc=$rc"

echo "92000 100000" >"$T/log"; run
awk 'length>38' "$T/out" | grep -q . && no "line over 38 cols" || ok "lines <= 38 cols"
"$C" >/dev/null 2>&1; [ $? = 2 ] && ok "no --hours: exit 2" || no "usage exit"
# #1725 hourly merges 1,15,9,9: 4 h avg 8.5 meets >= 8; the old rule
# (single hour >= 10) would miss on the hours with 1 and 9
for m in 9 9 15 1 1; do echo "{\"merges_h\":$m,\"merges_h_4h\":8.5}"; done >"$T/ov"
i=0; for t in 93000 95000 97000 99000 99900; do i=$((i+1))
  python3 -I -c '
import json, sys
r = json.loads(sys.argv[1]); r.update(json.loads(sys.argv[2])); r["t"] = int(sys.argv[3])
print(json.dumps(r))' "$GOOD" "$(sed -n ${i}p "$T/ov")" $t; done >"$F"
echo "92000 100000" >"$T/log"; run; rc=$?
[ $rc = 0 ] && grep -q "merges_h: met" "$T/out" && ok "1,15,9,9: met on the 4 h average" || no "1,15,9,9 rc=$rc $(cat "$T/out")"
python3 -I -c 'import json,sys; v=[json.loads(l)["merges_h"] for l in open(sys.argv[1])]; sys.exit(0 if any(x<10 for x in v) else 1)' "$F" && ok "1,15,9,9: old single-hour rule (>= 10) misses" || no "fixture has no bad hour"
rows '{"merges_h_4h":null}' >"$F"; run; rc=$?
[ $rc = 1 ] && grep -q "merges_h: no data" "$T/out" && ok "old rows (no 4 h field): no data" || no "no 4h rc=$rc"
exit $fail
