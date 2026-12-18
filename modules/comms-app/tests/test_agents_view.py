#!/usr/bin/env python3
"""test_agents_view.py: fake journals (ok, stuck, missing) for #1220.
Run: python3 -I test_agents_view.py ; prints PASS/FAIL, "failed N"."""
import json, os, sys, tempfile, time
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import agents_view as av  # noqa: E402

fails = 0


def check(n, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + n)
    fails += 0 if ok else 1


def journal(st, d, name, body, raw=None):
    p = os.path.join(st, d, "journal")
    os.makedirs(p)
    with open(os.path.join(p, name), "w") as f:
        f.write(raw if raw is not None else json.dumps(body))


with tempfile.TemporaryDirectory() as st:
    now = time.time()
    n = "2026-12-17-120000.json"
    journal(st, "a", n, {"status": "ok", "last_action": "filed 2 cards"})
    journal(st, "b", n, {"status": "ok", "blockers": ["gh 403"]})
    journal(st, "d", n, None, raw="{not json")
    journal(st, "e", n, {"status": "ok"})
    os.utime(os.path.join(st, "e", "journal", n), (now - 99999, now - 99999))
    os.utime(os.path.join(st, "a", "journal", n), (now, now))
    os.utime(os.path.join(st, "b", "journal", n), (now, now))
    L = [{"name": k, "dir": k, "every": 600} for k in "abcde"]  # c missing
    v = {x["name"]: x for x in av.agents_view(st, now, L)}
    check("ok", v["a"]["state"] == "ok" and v["a"]["last_action"] == "filed 2 cards")
    check("stuck on blocker", v["b"]["state"] == "stuck" and v["b"]["blockers"] == ["gh 403"])
    check("missing -> no data, kept", v["c"]["state"] == "no data")
    check("bad json -> no data, kept", v["d"]["state"] == "no data")
    check("old -> off", v["e"]["state"] == "off")
    check("all agents listed", len(v) == 5)
    t = av.render_text(list(v.values()))
    check("38 columns", max(map(len, t.split("\n"))) <= 38)
    check("next = last + every", v["a"]["next"] == av._cst(now + 600))

if __name__ == "__main__":
    print(f"failed {fails}")
    sys.exit(1 if fails else 0)
