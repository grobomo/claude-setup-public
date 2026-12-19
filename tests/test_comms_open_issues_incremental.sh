#!/usr/bin/env bash
# Tests #1508: open_issues() reads all pages when cold, then only
# issues changed since the last read, and a full read every 30 min.
# Stub gh, no network. Usage: bash tests/test_comms_open_issues_incremental.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
python3 -I - "${SRC:-$ROOT/modules/comms-app/serve-comms-app.py}" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
calls = []
def iss(n, state="open", t="a"): return {"number": n, "state": state, "title": t}
DATA = [iss(n) for n in range(250, 0, -1)]  # 250 open: 3 pages
def fake(path, *a, **k):
    calls.append(path)
    if "state=open" in path:
        p = int(path.split("&page=")[1])
        return DATA[(p-1)*100:p*100]
    assert "state=all&since=" in path, path
    return CHANGED
m.gh = fake
ok = True
def check(name, c):
    global ok
    print(("PASS " if c else "FAIL ") + name); ok = ok and c
CHANGED = []
r = m.open_issues()
check("cold: 250 issues", len(r) == 250)
check("cold: page 1, then a wave of 4", len(calls) == 5 and all("state=open" in c for c in calls))
calls.clear()
CHANGED = [iss(5, "closed"), iss(251), iss(7, "open", "edited")]
r = m.open_issues()
nums = [i["number"] for i in r]
check("incr: one call", len(calls) == 1 and "since=" in calls[0])
check("incr: closed removed", 5 not in nums and len(r) == 250)
check("incr: new added first", nums[0] == 251)
check("incr: edit replaces", [i for i in r if i["number"] == 7][0]["title"] == "edited")
calls.clear()
m.OPEN_STATE["full"] -= m.OPEN_FULL_S + 1
CHANGED = []
r = m.open_issues()
check("30 min: full read again", len(calls) == 5 and "state=open" in calls[0])
check("30 min: copy rebuilt from full", len(r) == 250)
sys.exit(0 if ok else 1)
PY
