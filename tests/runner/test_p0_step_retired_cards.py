#!/usr/bin/env python3
"""#4741 (part of #1728): a retired non-user key gets one card; a twin of
a carded key is skipped and its carded row says so; keys a title, a
commit, a built-keys row or another row names get none."""
import json
import atexit
import os
import shutil
import stat
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "runner"))
import p0_step  # noqa: E402

d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
now = time.time()
feed = os.path.join(d, "feed.jsonl")
claims = os.path.join(d, "claims.jsonl")
log = os.path.join(d, "board.log")
board = os.path.join(d, "board")
titles = os.path.join(d, "titles.txt")
open(titles, "w").write("#1 dl-titled: x\n")
open(os.path.join(d, "built-keys.txt"), "w").write("dl-built t|w|m\n")
with open(board, "w") as f:
    f.write('#!/bin/sh\necho "$@" >> %s\n' % log)
os.chmod(board, os.stat(board).st_mode | stat.S_IEXEC)
os.environ.update(P0_STEP_TITLES_CMD="cat " + titles, P0_STEP_BODY_CMD="true",
                  STATE_DIR=d, GH="false")
keys = ["dl-a", "dl-twin", "dl-solo", "dl-titled", "dl-built", "dl-user",
        "dl-low"]
text = {"dl-a": "#3900 step 6", "dl-twin": "#3900 step 6",
        "dl-solo": "other job"}
with open(feed, "w") as f:
    for k in keys:
        f.write(json.dumps({"kind": "delegate", "key": k,
                            "title": text.get(k, "t " + k), "t": 1}) + "\n")
with open(claims + ".retired", "w") as f:
    for k in keys:
        f.write(json.dumps({"key": k, "kind": "retired", "claims": 2,
                            "priority": "user" if k == "dl-user" else "",
                            "t": 1}) + "\n")
json.dump({k: (1 if k == "dl-low" else 2) for k in keys},
          open(claims + ".counts", "w"))
fails = []


def calls():
    try:
        return open(log).read().splitlines()
    except OSError:
        return []


got = p0_step.file_user_cards(feed, claims, "", now, 2, board)
if sorted(got) != ["dl-a", "dl-solo"]:
    fails.append("FAIL filed %r" % got)
c = calls()
if len(c) != 2 or not all(x.startswith("add Queued dl-") for x in c):
    fails.append("FAIL board calls %r" % c)
if not any("#3900 step 6" in x for x in c):
    fails.append("FAIL card title lacks the delegate text")
car = json.load(open(claims + ".carded"))
if car.get("dl-twin") != "twin of dl-a":
    fails.append("FAIL twin row %r" % car.get("dl-twin"))
for k in ("dl-titled", "dl-built", "dl-user", "dl-low"):
    if k in car:
        fails.append("FAIL %s wrongly handled" % k)
if p0_step.file_user_cards(feed, claims, "", now, 2, board) or len(calls()) != 2:
    fails.append("FAIL second run filed again")
# a commit naming a key: no card
os.unlink(claims + ".carded")
os.unlink(log)
lg = os.path.join(d, "main.log")
open(lg, "w").write("#9 Fix dl-solo\n")
got = p0_step.file_user_cards(feed, claims, lg, now, 2, board)
if got != ["dl-a"]:
    fails.append("FAIL with commit filed %r" % got)
print("\n".join(fails) or "PASS")
sys.exit(1 if fails else 0)
