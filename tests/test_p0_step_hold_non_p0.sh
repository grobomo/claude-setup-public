#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4784: while a P0 is on, p0_step.py hold keeps a step key only on
# cards that are part of the P0; a non-P0 card is logged 'not held'.
# No P0 (no --p0): unchanged (#4247).
D=$(cd "$(dirname "$0")/.." && pwd)
P=$D/modules/runner/p0_step.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export P0_STEP_LEASE_S=0
F=$T/feed
for k in a b c; do
  echo "{\"kind\":\"delegate\",\"key\":\"dl-$k$k$k$k$k$k$k$k\",\"fact\":\"$k\"}"
done > "$F"
C=$T/claims
python3 -I "$P" pick --workers w,w,w --feed "$F" --claims "$C" >/dev/null
out=$(python3 -I "$P" hold --claims "$C" --open 10,20 --p0 20 \
  --hold dl-aaaaaaaa:10 --hold dl-bbbbbbbb:20 2>"$T/err")
[ "$out" = "held dl-bbbbbbbb" ] && ok "P0 card holds, non-P0 not" || no "out: $out"
grep -q "dl-aaaaaaaa not held: card 10 is not P0" "$T/err" && ok "not-held log line" || no "log: $(cat "$T/err")"
fr=$(python3 -I "$P" free --feed "$F" --claims "$C")
echo "$fr" | grep -qx dl-bbbbbbbb && no "P0-held key offered" || ok "P0-held key waits"
out=$(python3 -I "$P" hold --claims "$C" --open 10 --hold dl-cccccccc:10)
[ "$out" = "held dl-cccccccc" ] && ok "no P0: non-P0 card holds as before" || no "no-P0 out: $out"
# Router: P0 file names card 20; #21 is p0-of-20, #10 is not.
R=$T/r; mkdir -p "$R"; RC=$R/claims
echo '{"card": 20}' > "$R/P0"
python3 -I "$P" pick --workers w,w --feed "$F" --claims "$RC" >/dev/null
rout=$(STATE_DIR=$R XDG_STATE_HOME=$R P0_STEP_CLAIMS=$RC python3 -I - "$D" 2>&1 <<'PY'
import importlib.machinery as m, importlib.util as u, os, sys
f = os.path.join(sys.argv[1], "tools", "route-cards-to-workers")
ld = m.SourceFileLoader("rc", f)
rc = u.module_from_spec(u.spec_from_loader("rc", ld))
ld.exec_module(rc)
r = rc.Router(False)
cards = [{"number": 10, "state": "OPEN", "labels": []},
         {"number": 20, "state": "OPEN", "labels": []},
         {"number": 21, "state": "OPEN", "labels": ["p0-of-20"]}]
res = ("Step key skipped: dl-aaaaaaaa (#10)\n"
       "Step key skipped: dl-bbbbbbbb (#21)\n")
r.split_key_skipped(5, "w", res, cards)
PY
)
echo "$rout" | grep -q "step key dl-bbbbbbbb skipped" && ok "router: p0-of card holds" || no "router: $rout"
echo "$rout" | grep -q "step key dl-aaaaaaaa skipped" && no "router held on non-P0 #10" || ok "router: non-P0 card not held"
grep -q "build the key anyway and let that card rebase" "$D/tools/route-start" && ok "prompt tells run to build" || no "prompt line"
exit $fail
