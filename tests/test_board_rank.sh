#!/usr/bin/env bash
# Tests tools/board list order (#145) and
# cards-json (#239): per column by
# priority (field, then P label, else 3), then pinned,
# then number. Fake GraphQL page, no network.
# Usage: bash tests/test_board_rank.sh
set -u
unset BOARD  # #777: the caller's BOARD must not pick the tool under test
SRC=$(cd "$(dirname "$0")/.." && pwd)
# #751: list and cards-json share a cache file; off here, so this test
# never writes the real state dir and each call sees NODES as changed.
BOARD_CARDS_TTL=0 python3 -I - "${BOARD:-$SRC/tools/board}" <<'PY'
import importlib.machinery, importlib.util, io, sys
from contextlib import redirect_stdout
ld = importlib.machinery.SourceFileLoader("board", sys.argv[1])
b = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("board", ld))
ld.exec_module(b)
def node(n, st, labels=(), prio=None):
    f = [{"name": prio, "field": {"name": "Priority"}}] if prio else []
    f.append({"name": "P0", "field": {"name": "Other"}})
    return {"id": str(n), "updatedAt": "x",
            "fieldValueByName": {"name": st},
            "content": {"number": n, "title": "t%d" % n,
                        "state": "OPEN",
                        "labels": {"nodes": [{"name": l} for l in labels]},
                        "issueFieldValues": {"nodes": f}}}
NODES = [node(1, "Queued"), node(2, "Queued", ["pinned"]),
         node(3, "Queued", ["P1"]), node(4, "Queued", prio="P2"),
         node(5, "Queued", ["P0"], prio="P4"),
         node(6, "Now", prio="P4"), node(7, "Queued", ["pinned", "P1"])]
seen = []
class B(b.Board):
    def __init__(self): self._status = ("p", "f", {"Now": "a", "Queued": "b"})
    def project_query(self, body, args=()):
        seen.append(body)
        return {"items": {"pageInfo": {"hasNextPage": False}, "nodes": NODES}}
out = io.StringIO()
with redirect_stdout(out):
    B().list(["Now", "Queued"])
got = [l.split()[0] for l in out.getvalue().splitlines()]
want = ["#6", "#7", "#3", "#4", "#2", "#1", "#5"]
ok = got == want and "issueFieldValues" in seen[0]
print(("PASS" if ok else "FAIL") + "  BR1 order: column, prio, pinned, number:", got)
r = b.rank_of({"labels": {"nodes": [{"name": "P2"}]}})
ok2 = r == {"prio": 2, "pin": False} and b.rank_of({}) == {"prio": 3, "pin": False}
print(("PASS" if ok2 else "FAIL") + "  BR2 rank_of: P label, default 3:", r)
# #239: cards-json = issue cards only, with labels
import json
NODES.append({"id": "d", "updatedAt": "x", "content": {"title": "draft"},
              "fieldValueByName": {"name": "Queued"}})
NODES[2]["content"]["state"] = "CLOSED"
out = io.StringIO()
with redirect_stdout(out):
    B().cards_json()
j = json.loads(out.getvalue())
c3 = [x for x in j if x["number"] == 3]
ok3 = (len(j) == 7 and c3 == [{"number": 3, "status": "Queued", "prio": 1,
       "pin": False, "state": "CLOSED", "labels": ["P1"], "agent": None,
       "updated": "x", "iu": None, "title": "t3"}]
       and [x["labels"] for x in j if x["number"] == 7] == [["pinned", "P1"]])
print(("PASS" if ok3 else "FAIL") + "  BR3 cards-json: issues, labels, state:", c3)
# #307: list tags worker-ok cards; #347: snapshot_set keeps the tag on a move
import os, tempfile
NODES[0]["content"]["labels"]["nodes"].append({"name": "worker-ok"})
out = io.StringIO()
with redirect_stdout(out):
    B().list(["Queued"])
ls = out.getvalue().splitlines()
snapdir = tempfile.mkdtemp()
import atexit, shutil
atexit.register(shutil.rmtree, snapdir, True)  # #1097: no leak
snap = os.path.join(snapdir, "snap.txt")
os.environ["BOARD_SNAPSHOT"] = snap
open(snap, "w").write("#1 [Queued] t1 {worker-ok}\n")
b.snapshot_set(1, "Now")
ok4 = ("#1 [Queued] t1 {worker-ok}" in ls
       and "#2 [Queued] t2" in ls
       and open(snap).read() == "#1 [Now] t1 {worker-ok}\n")
print(("PASS" if ok4 else "FAIL") + "  BR4 list tags worker-ok (#307)")
# #297: list marks the owner ({claude2}) before {worker-ok}; no Agent ->
# no tag. #423: snapshot_set without fresh labels keeps all old tags
NODES[0]["agent"] = {"name": "claude2"}
NODES[5]["agent"] = {"name": "claude2"}
out = io.StringIO()
with redirect_stdout(out):
    B().list(["Now", "Queued"])
ls = out.getvalue().splitlines()
open(snap, "w").write("#1 [Queued] t1 {claude2} {worker-ok}\n#6 [Now] t6 {claude2}\n#9 [Now] x {y} z\n")
b.snapshot_set(1, "Now"); b.snapshot_set(6, "Queued"); b.snapshot_set(9, "Now")
ok5 = ("#1 [Queued] t1 {claude2} {worker-ok}" in ls
       and "#6 [Now] t6 {claude2}" in ls
       and "#2 [Queued] t2" in ls
       and "agent:fieldValueByName" in seen[-1]
       and open(snap).read() == "#1 [Now] t1 {claude2} {worker-ok}\n#6 [Queued] t6 {claude2}\n#9 [Now] x {y} z\n")
print(("PASS" if ok5 else "FAIL") + "  BR5 list marks owner; snapshot_set keeps it (#297, #423)")
# #358: list tags blocked cards after worker-ok; #423: snapshot_set keeps
# old tags without an item, and writes the item's truth with one
NODES[0]["content"]["labels"]["nodes"].append({"name": "blocked"})
NODES[1]["content"]["labels"]["nodes"].append({"name": "blocked"})
out = io.StringIO()
with redirect_stdout(out):
    B().list(["Queued"])
ls = out.getvalue().splitlines()
open(snap, "w").write("#1 [Queued] t1 {worker-ok} {blocked}\n#2 [Queued] t2 {blocked}\n")
b.snapshot_set(1, "Now"); b.snapshot_set(2, "Waiting on user")
ok6 = (any(l.startswith("#1 ") and l.endswith("{worker-ok} {blocked}") for l in ls)
       and "#2 [Queued] t2 {blocked}" in ls
       and open(snap).read() == "#1 [Now] t1 {worker-ok} {blocked}\n#2 [Waiting on user] t2 {blocked}\n")
print(("PASS" if ok6 else "FAIL") + "  BR6 list tags blocked; snapshot_set keeps it (#358, #423)")
# #423: with an item (labels known) the tags are its truth: a label
# removed on GitHub drops the tag, the Agent field sets the owner
b.snapshot_set(2, "Queued", item={"labels": ["worker-ok"], "agent": "claude4"})
b.snapshot_set(1, "Queued", item={"labels": []})
ok7 = open(snap).read() == "#2 [Queued] t2 {claude4} {worker-ok}\n#1 [Queued] t1\n"
print(("PASS" if ok7 else "FAIL") + "  BR7 snapshot_set with an item writes its full tag set (#423)", repr(open(snap).read()))
sys.exit(0 if ok and ok2 and ok3 and ok4 and ok5 and ok6 and ok7 else 1)
PY
