#!/usr/bin/env python3
"""test_list_board_rows.py: a Now card the GitHub copy lacks gets a
row from its board-snapshot.txt line (#3219).

The list serves an old GitHub copy (up to ~2 min) while it refreshes;
a new Now card must still show, with its worker and P0 chip.
Run: python3 -I test_list_board_rows.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, shutil
import importlib.util, json, os, sys, tempfile

H = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(H, "..", "serve-comms-app.py")
sp = importlib.util.spec_from_file_location("app", SRC)
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def iss(n, title):
    return {"number": n, "title": title, "updated_at": "2026-12-15",
            "labels": [], "comments": 1}


st = tempfile.mkdtemp()
atexit.register(shutil.rmtree, st, True)
app.STATE = st
app.MGR_REPO = ""
with open(os.path.join(st, "P0"), "w") as f:
    json.dump({"card": 1728, "old": "P2", "who": "u", "when": "x"}, f)
with open(os.path.join(st, "board-snapshot.txt"), "w") as f:
    f.write("#9001 [Now] T (part of #1728) {claude3} {p0-of-1728}\n"
            "#9002 [Now] snapshot title {p0-of-1728}\n"
            "#9003 [Queued] Q only here\n")
app.board = lambda full=False, raw=False: {
    9001: "Now", 9002: "Now", 9003: "Queued"}
app.now_workers = lambda: {9001: "claude3"}
app.heartbeat_routes = lambda *a: {}
app.github_lists = lambda fresh=False: ({}, [iss(9002, "GitHub title")])

rows = app.issue_list()
by = {}
for r in rows:
    by.setdefault(r["n"], []).append(r)
r1 = (by.get(9001) or [{}])[0]
check("Now card only in snapshot: row with w claude3, z 1728",
      r1.get("w") == "claude3" and r1.get("z") == "1728"
      and r1.get("title") == "T (part of #1728)")
check("card in both: one row, the GitHub title",
      len(by.get(9002, [])) == 1 and by[9002][0]["title"] == "GitHub title")
check("Queued card only in snapshot: no row", 9003 not in by)
print("failed", fails)
sys.exit(1 if fails else 0)
