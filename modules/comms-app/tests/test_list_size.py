#!/usr/bin/env python3
"""test_list_size.py: the list JSON stays small (#925), and a cache
refresh never shows an empty cache (#925).

Stubs the GitHub reads; 538 open cards with long bodies. Run:
python3 -I test_list_size.py. Prints PASS/FAIL and "failed N".
"""
import importlib.util, json, os, threading, time
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0
LIMIT = 150 * 1024
N = 538


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


issues = [{"number": k, "title": f"Card {k}: a title of some length for the list", "comments": 2,
           "labels": [{"name": "P2"}], "updated_at": "2026-12-16T10:00:00Z",
           "body": ("Plan: step one, step two. " * 200)} for k in range(1, N + 1)]
app.board = lambda full=False, raw=False: {k: "Queued" for k in range(1, N + 1)}
app.p0_read = lambda: None
app.now_workers = lambda: {}
app.heartbeat_routes = lambda now=None: {}
app.ram_wait = lambda now=None: ""
real_github_lists = app.github_lists
app.github_lists = lambda fresh=False: ({}, issues)

body = app.list_json(app.issue_list())
rows = json.loads(body)
check(f"S1 {N} rows", len(rows) == N)
check(f"S2 list JSON under 150 KB (is {len(body) // 1024} KB)", len(body.encode()) < LIMIT)
check("S3 a body is cut to LIST_BODY chars", max(len(r["b"]) for r in rows) <= app.LIST_BODY)
sizes = {k: sum(len(json.dumps(r[k])) for r in rows) for k in rows[0]}  # before omission
sent = json.loads(body)
check("S6 empty optional fields are left out, required ones stay",
      all(k not in sent[0] for k in ("w", "z", "y", "pin", "grp")) and all(k in sent[0] for k in app.LIST_KEEP))
print("top fields (bytes):", sorted(sizes.items(), key=lambda kv: -kv[1])[:5])

# a refresh swaps the cache without clear(): a reader never sees it empty
class Spy(dict):
    cleared = 0

    def clear(self):
        Spy.cleared += 1
        super().clear()


app.github_lists = real_github_lists
app.LIST_CACHE = Spy({"t": 0, "asks": {}, "issues": []})
app.newest_comments = lambda: []
app.open_issues = lambda: issues[:3]
app.open_asks = lambda comments, iss: {}
a, i = app.github_lists(fresh=True)
check("S4 refresh stores the new list", len(i) == 3 and len(app.LIST_CACHE["issues"]) == 3)
check("S5 refresh does not clear() the cache first", Spy.cleared == 0)

print(f"failed {fails}")
raise SystemExit(1 if fails else 0)
