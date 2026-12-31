#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4523 (part of #1728): a split run fills its batch (claims up to k keys,
# held keys skipped) and split_backoff ends on the next tick when a step
# key is free (floor only when none is free or the Plan read failed).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
P=$D/modules/runner/p0_step.py
export STATE_DIR=$T/state PLANNER_STATE_DIR=$T/pl
mkdir -p "$STATE_DIR" "$PLANNER_STATE_DIR"
F=$PLANNER_STATE_DIR/planner-feed.jsonl
C=$PLANNER_STATE_DIR/p0-step-claims.jsonl
export P0_STEP_FEED=$F P0_STEP_CLAIMS=$C P0_STEP_TICKS=$T/ticks
unset P0_STEP_KEYS_MAX
for i in 01 02 03 04 05 06 07 08 09 10; do
  echo "{\"key\":\"dl-k$i\",\"kind\":\"delegate\",\"title\":\"T$i\"}"; done >"$F"
keys() {  # route-start's p0_step_keys for k (a)
  python3 -I - "$D/tools/route-start" "$1" <<'PY'
import sys
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("rs", sys.argv[1]).load_module()
print(" ".join(m.p0_step_keys("claude2", m.p0_step_keys_max(sys.argv[2]))))
import os
for f in m.MAIN_LOGS:  # route-start unlinks these at exit; a caller of p0_step_keys must too
    os.path.exists(f) and os.unlink(f)
PY
}
# (a) k 8, 10 free keys: 8 claimed (was 3)
out=$(keys 8)
[ "$(echo "$out" | wc -w)" = 8 ] && ok "a k 8 with 10 free keys claims 8" || no "a: $out"
# env cap still lowers it
rm -f "$C" "$C.counts"
out=$(P0_STEP_KEYS_MAX=2 keys 8)
[ "$(echo "$out" | wc -w)" = 2 ] && ok "a2 P0_STEP_KEYS_MAX=2 caps at 2" || no "a2: $out"
rm -f "$C" "$C.counts"
out=$(P0_STEP_KEYS_MAX=junk keys 4)
[ "$(echo "$out" | wc -w)" = 4 ] && ok "a3 bad env value is no cap" || no "a3: $out"
# (b) a held key is not handed out; the rest fill the batch
rm -f "$C" "$C.counts"
python3 -I "$P" pick --workers w --feed "$F" --claims "$C" >/dev/null   # claims dl-k01
python3 -I "$P" hold --claims "$C" --open 77 --hold dl-k01:77 >/dev/null
out=$(keys 9)
if echo "$out" | grep -qw dl-k01; then no "b held key picked: $out"
elif [ "$(echo "$out" | wc -w)" = 9 ]; then ok "b held key skipped, 9 others claimed"
else no "b: $out"; fi
# (c), (d) split_backoff
bo() {  # bo NOW: split_backoff after an empty/partial split at t=1000, same Plan
  python3 -I - "$D/tools/route-cards-to-workers" "$1" <<'PY'
import sys
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("rcw", sys.argv[1]).load_module()
r = m.Router.__new__(m.Router)
r.plan_hash = lambda n: "h1"
r.split_sig = lambda n, cards: [1, 2]   # the open p0 cards changed since the split
print(r.split_backoff(9, int(sys.argv[2]), []))
PY
}
export ROUTE_SPLIT_BACKOFF_S=3600 ROUTE_SPLIT_FLOOR_S=900
echo '{"9": {"plan": "h1", "t": 1000, "sig": [1]}}' >"$STATE_DIR/split-empty.json"
rm -f "$C" "$C.counts"
a=$(bo 1060)   # one tick (60 s) later, a key is free
[ "$a" = False ] && ok "c partial split plus a free key: next tick may split" || no "c: $a"
# (d) no free key: the floor holds, then ends
echo '{"key":"c1","kind":"card","title":"t"}' >"$F"
a=$(bo 1060); b=$(bo 2000)
[ "$a" = True ] && [ "$b" = False ] && ok "d no free key: floor 900 s kept" || no "d: $a $b"
# same Plan, nothing changed, no free key: backs off to ROUTE_SPLIT_BACKOFF_S
echo '{"9": {"plan": "h1", "t": 1000}}' >"$STATE_DIR/split-empty.json"
a=$(bo 3000)
[ "$a" = True ] && ok "d2 no free key, nothing changed: still backed off" || no "d2: $a"
exit $fail
