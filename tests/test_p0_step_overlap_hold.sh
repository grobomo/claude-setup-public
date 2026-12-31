#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4247: a split that skips its step key on overlap with open cards
# gives the claim back (p0_step.py hold); the key waits until those
# cards close; a skip naming no open card still counts; reset brings
# back retired keys nothing names.
D=$(cd "$(dirname "$0")/.." && pwd)
P=$D/modules/runner/p0_step.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
F=$T/feed; C=$T/claims
export P0_STEP_LEASE_S=0
cat > "$F" <<'J'
{"kind":"delegate","key":"dl-aaaaaaaa","fact":"a"}
{"kind":"delegate","key":"dl-bbbbbbbb","fact":"b"}
J
cnt() { python3 -c 'import json,sys;print(json.load(open(sys.argv[1])).get(sys.argv[2],0))' "$C.counts" "$1"; }
python3 -I "$P" pick --workers w --feed "$F" --claims "$C" >/dev/null
[ "$(cnt dl-aaaaaaaa)" = 1 ] && ok "pick counts 1" || no "pick count"
out=$(python3 -I "$P" hold --claims "$C" --open 10,11 --hold dl-aaaaaaaa:10)
[ "$out" = "held dl-aaaaaaaa" ] && ok "hold prints key" || no "hold out: $out"
[ "$(cnt dl-aaaaaaaa)" = 0 ] && ok "named overlap skip: count unchanged" || no "count after hold $(cnt dl-aaaaaaaa)"
fr=$(python3 -I "$P" free --feed "$F" --claims "$C")
echo "$fr" | grep -qx dl-aaaaaaaa && no "held key offered" || ok "held key not free while #10 open"
python3 -I "$P" hold --claims "$C" --open 11 >/dev/null
fr=$(python3 -I "$P" free --feed "$F" --claims "$C")
echo "$fr" | grep -qx dl-aaaaaaaa && ok "key back once #10 closed" || no "key not back: $fr"
python3 -I "$P" pick --workers w,w --feed "$F" --claims "$C" >/dev/null
out=$(python3 -I "$P" hold --claims "$C" --open 11 --hold dl-bbbbbbbb:99)
[ -z "$out" ] && [ "$(cnt dl-bbbbbbbb)" = 1 ] && ok "skip naming no open card still counts" || no "closed-card skip: $out $(cnt dl-bbbbbbbb)"
echo '{"kind":"note","title":"x","fact":"dl-cccccccc"}' >> "$F"
echo '{"dl-aaaaaaaa":2,"dl-bbbbbbbb":2,"dl-cccccccc":2,"dl-dddddddd":3}' > "$C.counts"
echo "#5 work for dl-dddddddd" > "$T/titles"
echo "#1 dl-bbbbbbbb done" > "$T/log"
out=$(python3 -I "$P" reset --feed "$F" --claims "$C" --titles "$T/titles" --main-log "$T/log")
[ "$out" = "reset dl-aaaaaaaa" ] && ok "reset only the unnamed retired key" || no "reset out: $out"
[ "$(cnt dl-aaaaaaaa)" = 0 ] && [ "$(cnt dl-bbbbbbbb)" = 2 ] && [ "$(cnt dl-dddddddd)" = 3 ] && ok "named keys keep counts" || no "counts after reset"
grep -q "Step key skipped: {key}" "$D/tools/route-start" && ok "prompt names the skip line" || no "prompt line"
grep -q "def split_key_skipped" "$D/tools/route-cards-to-workers" && ok "router parses skip line" || no "router handler"
# Run the router's split_key_skipped on a sample result (PR review).
R=$T/r; mkdir -p "$R"; RC=$R/claims
python3 -I "$P" pick --workers w,w --feed "$F" --claims "$RC" >/dev/null
rout=$(XDG_STATE_HOME=$R P0_STEP_CLAIMS=$RC python3 -I - "$D" <<'PY'
import importlib.machinery as m, importlib.util as u, os, sys
f = os.path.join(sys.argv[1], "tools", "route-cards-to-workers")
ld = m.SourceFileLoader("rc", f)
rc = u.module_from_spec(u.spec_from_loader("rc", ld))
ld.exec_module(rc)
r = rc.Router(False)
cards = [{"number": 10, "state": "OPEN"},
         {"number": 12, "state": "CLOSED"},
         {"number": 13, "state": "OPEN"}]
res = ("done\nStep key skipped: dl-aaaaaaaa (#10 #11)\n"
       "Step key skipped: dl-bbbbbbbb (#12)\n")
r.split_key_skipped(5, "w", res, cards)
PY
)
rcnt() { python3 -c 'import json,sys;print(json.load(open(sys.argv[1])).get(sys.argv[2],0))' "$RC.counts" "$1"; }
echo "$rout" | grep -q "step key dl-aaaaaaaa skipped" && ok "router: hold line printed" || no "router out: $rout"
[ "$(rcnt dl-aaaaaaaa)" = 0 ] && ok "router: open-card skip drops count" || no "router count a $(rcnt dl-aaaaaaaa)"
[ "$(rcnt dl-bbbbbbbb)" = 1 ] && ok "router: closed-only skip not held" || no "router count b $(rcnt dl-bbbbbbbb)"
# #4506: a holder in Verify frees the key; Now, Parked and a card with
# no status keep it held. One fixture card per status.
V=$T/v; mkdir -p "$V"; VC=$V/claims; VF=$V/feed
for k in a b c d; do
  echo "{\"kind\":\"delegate\",\"key\":\"dl-${k}${k}${k}${k}${k}${k}${k}${k}\",\"fact\":\"$k\"}"
done > "$VF"
python3 -I "$P" pick --workers w,w,w,w --feed "$VF" --claims "$VC" >/dev/null
vout=$(XDG_STATE_HOME=$V P0_STEP_CLAIMS=$VC python3 -I - "$D" <<'PY'
import importlib.machinery as m, importlib.util as u, os, sys
f = os.path.join(sys.argv[1], "tools", "route-cards-to-workers")
ld = m.SourceFileLoader("rc", f)
rc = u.module_from_spec(u.spec_from_loader("rc", ld))
ld.exec_module(rc)
r = rc.Router(False)
cards = [{"number": 20, "state": "OPEN", "status": "Verify"},
         {"number": 21, "state": "OPEN", "status": "Now"},
         {"number": 22, "state": "OPEN", "status": "Parked"},
         {"number": 23, "state": "OPEN"}]
res = ("Step key skipped: dl-aaaaaaaa (#20)\n"
       "Step key skipped: dl-bbbbbbbb (#21)\n"
       "Step key skipped: dl-cccccccc (#22)\n"
       "Step key skipped: dl-dddddddd (#23)\n")
r.split_key_skipped(5, "w", res, cards)
PY
)
vfree=$(python3 -I "$P" free --feed "$VF" --claims "$VC")
echo "$vfree" | grep -qx dl-aaaaaaaa && ok "Verify holder: key offered by free" || no "Verify key held: $vout / $vfree"
for k in dl-bbbbbbbb dl-cccccccc dl-dddddddd; do
  echo "$vfree" | grep -qx $k && no "$k offered while holder is Now/Parked/no status" || ok "$k stays held"
done
exit $fail
