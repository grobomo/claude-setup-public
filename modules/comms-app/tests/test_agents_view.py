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
    journal(st, "w", n, {"status": "ok"})
    journal(st, "x", n, {"status": "ok"})
    journal(st, "y", n, {"status": "ok"})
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

def put(st, rel, text, t=None):
    p = os.path.join(st, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(text)
    if t is not None:
        os.utime(p, (t, t))


with tempfile.TemporaryDirectory() as st:
    now = 1797336000.0  # 2026-12-15 06:00 CST
    # #1236 item 1: a real DATE.json journal is read, and the newest by
    # time wins over an older DATE-HHMMSS.json of the same day.
    put(st, "r/journal/2026-12-15.json", json.dumps({"status": "ok", "last_action": "date form"}), now)
    put(st, "r/journal/2026-12-15-010000.json", json.dumps({"status": "ok", "last_action": "old"}), now - 60)
    # item 2: inbox counts untriaged lines; filed counts today's rows only
    put(st, "r/inbox.jsonl", '{"run_id":1}\n{"run_id":2,"triaged":"x"}\nbad\n{"run_id":3}\n')
    put(st, "r/proposals.jsonl", '{"t":"2026-12-15T11:00:00Z"}\n{"t":"2026-12-15T05:00:00Z"}\n'
        '{"t":"2026-12-14T11:00:00Z"}\n{"t":"junk"}\n')
    # item 3: log (JSON lines) and stamp sources
    put(st, "al/agent.log", '{"event":"held"}\n{"event":"l4","key":"k"}\n', now)
    put(st, "rv/run.lock", "", now)
    L = [{"name": "r", "dir": "r", "every": 600, "inbox": "r/inbox.jsonl", "filed": "r/proposals.jsonl"},
         {"name": "al", "log": "al/agent.log", "every": 300, "inbox": "none.jsonl"},
         {"name": "rv", "stamp": "rv/run.lock", "every": 600},
         {"name": "gone", "log": "nope.log", "every": 300}]
    v = {x["name"]: x for x in av.agents_view(st, now, L)}
    check("DATE.json journal read", v["r"]["state"] == "ok" and v["r"]["last_action"] == "date form")
    check("inbox counts untriaged", v["r"]["inbox"] == "2")
    check("filed counts today (Chicago) only", v["r"]["cards_filed"] == "1")
    check("filed shown", "inbox 2 filed 1" in av.render_text([v["r"]]))
    check("missing inbox -> n/a", v["al"]["inbox"] == "n/a" and v["al"]["cards_filed"] == "n/a")
    check("log source: newest line", v["al"]["state"] == "ok" and v["al"]["last_action"] == "l4")
    check("stamp source: last run", v["rv"]["state"] == "ok" and v["rv"]["last"] == "06:00")
    check("missing log -> no data", v["gone"]["state"] == "no data")
    check("real AGENTS all have inbox and a source",
          all(a.get("inbox") and (a.get("dir") or a.get("log") or a.get("stamp")) for a in av.AGENTS))

if __name__ == "__main__":
    print(f"failed {fails}")
    sys.exit(1 if fails else 0)
