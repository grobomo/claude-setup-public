#!/bin/sh
# Tests for the per-worker tick rows of route-cards-to-workers (#1399).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export ROUTE_HEARTBEAT=$T/hb.json
cat >"$T/t.py" <<PY
import importlib.machinery, importlib.util, json, os
ld = importlib.machinery.SourceFileLoader("r", "$D/tools/route-cards-to-workers")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("r", ld))
ld.exec_module(m)
v = {"w1": {"state": "no-cards", "why": {"B": [1, [5]], "A": [2, [6]]}},
     "w2": {"state": "busy", "cards": []}}
m.beat(["w1", "w2"], verdict=v, queued_ok=[7, 8])
m.beat(["w1"], "limits")
PY
python3 -I "$T/t.py" || no "run"
K=$T/$(python3 -I -c 'print("router-worker-ticks.jsonl")')
python3 -I - "$K" <<'PY' && ok "one row per worker per tick" || no "rows"
import json, sys
r = [json.loads(x) for x in open(sys.argv[1])]
assert len(r) == 3, r
assert set(r[0]) == {"t", "w", "state", "why", "queued_ok"}
assert (r[0]["w"], r[0]["state"], r[0]["why"], r[0]["queued_ok"]) == ("w1", "no-cards", "A:2,B:1", 2)
assert r[1]["why"] == "" and r[2]["state"] == "limits"
PY
# bounded: a huge file is cut to its newest half
python3 -I -c '
import sys
with open(sys.argv[1], "w") as f:
    for i in range(20000):
        f.write("{\"t\":%d,\"w\":\"w1\",\"state\":\"busy\",\"why\":\"\",\"queued_ok\":0}\n" % i)' "$K"
python3 -I "$T/t.py"
n=$(wc -l <"$K"); sz=$(wc -c <"$K")
[ "$sz" -lt 1000000 ] && [ "$n" -gt 5000 ] && ok "size bounded ($n rows)" || no "bound $n $sz"
# an unwritable path never raises
ROUTE_WORKER_TICKS=/nonexistent/x/y python3 -I "$T/t.py" >/dev/null 2>&1 && ok "write failure never raises" || no "raise"
# #1630: a tick that stops early still writes an "error" row per worker
S=$T/st; mkdir -p "$S"
R="$D/tools/route-cards-to-workers"
skip() { env STATE_DIR="$S" ROUTE_DB="$S/routes.db" ROUTE_HEARTBEAT="$S/hb.json" ROUTE_WORKER_TICKS="$S/k.jsonl" ROUTE_REMOTE=0 ROUTE_WORKERS="w1 w2" "$@"; }
skip ROUTE_CARDS_CMD=false python3 -I "$R" >"$T/o1" 2>&1
grep -q "tick skipped" "$T/o1" || no "cards fail not hit: $(cat "$T/o1")"
python3 -I - "$S/k.jsonl" <<'PY2' && ok "cards-json failure writes error rows" || no "cards rows"
import json, sys
r = [json.loads(x) for x in open(sys.argv[1])]
assert [(x["w"], x["state"]) for x in r] == [("w1", "error"), ("w2", "error")], r
assert r[0]["why"].startswith("cards-json: "), r
PY2
[ -f "$S/hb.json" ] && no "skip wrote heartbeat" || ok "skip leaves heartbeat alone"
rm -f "$S/k.jsonl"
python3 -I -c 'import fcntl,sys,time; f=open(sys.argv[1],"w"); fcntl.flock(f,fcntl.LOCK_EX); time.sleep(30)' "$S/routes.db.lock" &
LP=$!; sleep 1
skip ROUTE_CARDS_CMD=false python3 -I "$R" >"$T/o2" 2>&1
kill $LP 2>/dev/null
grep -q "another route run is active" "$T/o2" || no "lock not hit: $(cat "$T/o2")"
python3 -I - "$S/k.jsonl" <<'PY2' && ok "held lock writes error rows" || no "lock rows"
import json, sys
r = [json.loads(x) for x in open(sys.argv[1])]
assert [(x["w"], x["state"], x["why"]) for x in r] == [("w1", "error", "lock-held"), ("w2", "error", "lock-held")], r
PY2

# #1595: an error tick names the failed step(s)
cat >"$T/e.py" <<PY
import importlib.machinery, importlib.util
ld = importlib.machinery.SourceFileLoader("r", "$D/tools/route-cards-to-workers")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("r", ld))
ld.exec_module(m)
print(m.error_why(["assign: KeyError: 'x'", "cards: RuntimeError: a:b", "assign: again"]))
print(m.error_why([]))
PY
python3 -I "$T/e.py" >"$T/e.out"
[ "$(head -1 "$T/e.out")" = "assign,cards" ] && [ "$(tail -1 "$T/e.out")" = "no-step-error" ] \
  && ok "error tick names failed steps" || no "error_why"
# real tick: cards read returns junk -> row why=cards
rm -f "$S/k.jsonl" "$S/hb.json"
skip ROUTE_CARDS_CMD="echo notjson" python3 -I "$R" >"$T/o3" 2>&1
python3 -I - "$S/k.jsonl" <<'PY2' && ok "failed cards read: row why=cards" || no "tick why: $(tail -5 "$T/o3")"
import json, sys
r = [json.loads(x) for x in open(sys.argv[1])]
# other steps may also fail where gh is missing: why lists step names
assert [(x["w"], x["state"]) for x in r] == [("w1", "error"), ("w2", "error")], r
assert all("cards" in x["why"].split(",") for x in r), r
PY2
exit $fail
