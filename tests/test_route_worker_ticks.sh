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
exit $fail
