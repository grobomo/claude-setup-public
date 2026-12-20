#!/bin/sh
# #1680: a router tick runs check-assignment-consistency and bumps
# assignment-mismatch.count ticks by 1; a failing check cannot stop it.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
R=$D/tools/route-cards-to-workers
S=$T/st; mkdir -p "$S"
echo '[{"number":7,"status":"Now","prio":1,"state":"OPEN","labels":[]}]' >"$T/cards.json"
tick() {
  env STATE_DIR="$S" ROUTE_DB="$S/routes.db" ROUTE_HEARTBEAT="$S/hb.json" \
    ROUTE_WORKER_TICKS="$S/k.jsonl" ROUTE_REMOTE=0 ROUTE_WORKERS="w1" \
    ROUTE_CARDS_CMD="cat $T/cards.json" XDG_STATE_HOME="$T" \
    python3 -I "$R" >"$T/o" 2>&1
}
tick
grep -q "^assignment-check: 1 mismatch: #7:now-no-route" "$T/o" \
  && ok "line in tick output" || no "line: $(cat "$T/o")"
C=$S/assignment-mismatch.count
grep -q "ticks=1 bad=1" "$C" && ok "tick 1 counted" || no "c1: $(cat "$C")"
tick
grep -q "ticks=2 bad=2" "$C" && ok "tick 2 counted" || no "c2: $(cat "$C")"
exit $fail
