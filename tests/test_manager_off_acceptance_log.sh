#!/bin/bash
# End to end (#1717): tools/manager-off writes manager-off.log,
# tools/check-manager-off-acceptance reads it. No hand-written log.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
M=$D/tools/manager-off
C=${CHECK_TOOL:-$D/tools/check-manager-off-acceptance}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export STATE_DIR=$T/st
NOW=$(date +%s)
GOOD='{"busy":{"w1":90},"since_merge_min":10,"p95_min":30,"merges_h":12,"merges_h_4h":9,"startable":5,"free":1,"p0_no_startable_min":0,"error_min_h":0,"open_prs":8,"ci_min_per_merge":10,"batch_ratio":1,"manager_actions":0,"claims_p95_s":5}'
F=$T/flow.jsonl
for d in 7000 5000 3000 1000 60; do
  python3 -I -c '
import json, sys
r = json.loads(sys.argv[1]); r["t"] = int(sys.argv[2])
print(json.dumps(r))' "$GOOD" $((NOW - d))
done >"$F"
chk() { CHECK_NOW=$(date +%s) "$C" --hours 2 --flow-file "$F" >"$T/out" 2>&1; }

# span 1: on, backdated to 2 h 5 min ago, then cleared
"$M" 240 >/dev/null || no "manager-off 240 failed"
touch -d "@$((NOW - 7500))" "$STATE_DIR/MANAGER-OFF"
"$M" --clear >/dev/null
[ -e "$STATE_DIR/MANAGER-OFF" ] && no "flag left after clear"
n=$(wc -l <"$STATE_DIR/manager-off.log" 2>/dev/null)
[ "$n" = 1 ] && ok "writer: one log line" || no "writer lines=$n"
chk; rc=$?
[ $rc = 0 ] && grep -q "flag: on all window" "$T/out" \
  && ok "real log: flag covered window" \
  || { no "real log: rc=$rc"; cat "$T/out"; }

# span 2: a later span starting 1 h ago leaves a gap = lapsed
: >"$STATE_DIR/manager-off.log"
"$M" 240 >/dev/null
touch -d "@$((NOW - 3600))" "$STATE_DIR/MANAGER-OFF"
"$M" --clear >/dev/null
chk; rc=$?
[ $rc = 1 ] && grep -q "flag: LAPSED" "$T/out" \
  && ok "real log, late start: LAPSED" || no "late start rc=$rc"
exit $fail
