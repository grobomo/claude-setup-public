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

with tempfile.TemporaryDirectory() as st:
    n = "2026-07-15-120000.json"
    journal(st, "w", n, {"status": "ok", "cards_filed": 3})
    journal(st, "x", n, {"status": "ok"})
    journal(st, "y", n, {"status": "ok", "cards_filed": "many"})
    jul = 1784116800.0  # 2026-07-15 12:00 UTC = 07:00 CDT
    dec = 1797336000.0  # 2026-12-15 12:00 UTC = 06:00 CST
    for k in "wxy":
        os.utime(os.path.join(st, k, "journal", n), (jul, jul))
    L = [{"name": k, "dir": k, "every": 600} for k in "wxy"]
    v = {x["name"]: x for x in av.agents_view(st, jul, L)}
    check("July is CDT", v["w"]["zone"] == "CDT" and v["w"]["last"] == "07:00")
    check("July next 07:10", v["w"]["next"] == "07:10")
    check("July line says CDT", "07:00 next 07:10 CDT" in av.render_text([v["w"]]))
    check("Dec is CST", av._zone(dec) == "CST" and av._cst(dec) == "06:00")
    check("cards_filed shown", v["w"]["cards_filed"] == "3" and "filed 3" in av.render_text([v["w"]]))
    check("cards_filed absent -> n/a", v["x"]["cards_filed"] == "n/a")
    check("cards_filed junk -> n/a", v["y"]["cards_filed"] == "n/a")

if __name__ == "__main__":
    print(f"failed {fails}")
    sys.exit(1 if fails else 0)
