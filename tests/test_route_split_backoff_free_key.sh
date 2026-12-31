#!/bin/bash
# #3737 (part of #1728): split back-off ends early when p0_step.py free
# has a free step key (#4523: on the next tick, no floor); free writes no claim.
# S= overrides the router.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
P=$D/modules/runner/p0_step.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export STATE_DIR=$T/state XDG_STATE_HOME=$T/xdg
export PLANNER_STATE_DIR=$T/planner
mkdir -p "$STATE_DIR" "$PLANNER_STATE_DIR"
export ROUTE_SPLIT_BACKOFF_S=3600 ROUTE_SPLIT_FLOOR_S=900
F=$PLANNER_STATE_DIR/planner-feed.jsonl
C=$PLANNER_STATE_DIR/p0-step-claims.jsonl
# split_backoff(9, NOW) after an empty split at t=1000, same Plan
bo() {
  python3 -I - "$S" "$1" <<'PY'
import sys
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("rcw", sys.argv[1]).load_module()
r = m.Router.__new__(m.Router)
r.plan_hash = lambda n: "h1"
print(r.split_backoff(9, int(sys.argv[2])))
PY
}
echo '{"9": {"plan": "h1", "t": 1000}}' >"$STATE_DIR/split-empty.json"
# 1: no free key (feed has no delegate row) -> back-off holds
echo '{"key":"c1","kind":"card","title":"t"}' >"$F"
out=$(python3 -I "$P" free --feed "$F" --claims "$C")
[ -z "$out" ] && [ "$(bo 1100)" = True ] && [ "$(bo 2500)" = True ] \
  && ok "1 no free key: back-off holds" || no "1: out=$out"
# 2: a free key -> the wait ends at once (#4523), before and after the floor
echo '{"key":"dl-1","kind":"delegate","title":"x"}' >"$F"
out=$(python3 -I "$P" free --feed "$F" --claims "$C")
a=$(bo 1100); b=$(bo 2000)
[ "$out" = dl-1 ] && [ "$a" = False ] && [ "$b" = False ] \
  && ok "2 free key: False before and after the floor" \
  || no "2: out=$out before=$a after=$b"
# 3: free with route-start's arguments keeps the claims file
echo '{"key":"dl-1","worker":"w","t":1}' >"$C"
echo '{"result":"none","keys":[]}' >"$T/ticks"
echo "subject" >"$T/mainlog"
h0=$(sha256sum <"$C")
P0_STEP_TICKS=$T/ticks P0_STEP_CLAIMS=$C python3 -I "$P" free \
  --feed "$F" --main-log "$T/mainlog" >/dev/null
[ "$(sha256sum <"$C")" = "$h0" ] && [ ! -e "$C.counts" ] \
  && [ ! -e "$C.lock" ] && ok "3 free writes no claim" \
  || no "3: claims changed"
exit $fail
