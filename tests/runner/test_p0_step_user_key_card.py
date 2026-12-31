#!/usr/bin/env python3
"""#4447 (part of #1728): a user key past the claim limit or older than
12 h with no card gets exactly one card through board add."""
import json
import os
import shutil
import stat
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "runner"))
import p0_step  # noqa: E402


def run(d):
    now = time.time()
    feed = os.path.join(d, "feed.jsonl")
    claims = os.path.join(d, "claims.jsonl")
    log = os.path.join(d, "board.log")
    board = os.path.join(d, "board")
    titles = os.path.join(d, "titles.txt")
    open(titles, "w").close()
    with open(board, "w") as f:
        f.write('#!/bin/sh\necho "$@" >> %s\n' % log)
    os.chmod(board, os.stat(board).st_mode | stat.S_IEXEC)
    os.environ["P0_STEP_TITLES_CMD"] = "cat " + titles
    rows = [{"kind": "delegate", "key": "dl-lim", "priority": "user",
             "title": "limit req", "t": now},
            {"kind": "delegate", "key": "dl-old", "priority": "user",
             "title": "old req", "t": now - 13 * 3600},
            {"kind": "delegate", "key": "dl-new", "priority": "user",
             "title": "new req", "t": now - 3600},
            {"kind": "delegate", "key": "dl-norm", "title": "n", "t": 1}]
    with open(feed, "w") as f:
        for r in rows:
            f.write(json.dumps(r) + "\n")
    with open(claims + ".counts", "w") as f:
        json.dump({"dl-lim": 2, "dl-norm": 2, "dl-new": 1}, f)
    fails = []

    def go():
        return p0_step.file_user_cards(feed, claims, "", now, 2, board)

    got = go()
    if sorted(got) != ["dl-lim", "dl-old"]:
        fails.append("FAIL first run filed %r" % got)
    if go():
        fails.append("FAIL second run filed again")
    try:
        lines = open(log).read().splitlines()
    except OSError:
        lines = []
    if len(lines) != 2 or not all(x.startswith("add Queued dl-")
                                  for x in lines):
        fails.append("FAIL board calls %r" % lines)
    # a key a card title names (closed or open) gets none
    os.unlink(claims + ".carded")
    open(titles, "w").write("dl-lim: limit req\n")
    if go() != ["dl-old"]:
        fails.append("FAIL titled key got a second card")
    n = len(p0_step.cardless_user_keys(feed, claims, "", now,
                                       "dl-lim dl-old", 2))
    if n != 0:
        fails.append("FAIL uncarded count %d, want 0" % n)
    # a user-flag row (the #4293 hold) is not a card: the key still gets one
    os.unlink(claims + ".carded")
    open(titles, "w").close()
    with open(feed, "a") as f:
        f.write(json.dumps({"kind": "user-flag", "key": "dl-lim",
                            "title": "dl-lim held", "claims": 2}) + "\n")
        f.write(json.dumps({"kind": "user-flag", "key": "dl-zz",
                            "title": "dl-old held", "claims": 2}) + "\n")
    # nor is any other row of the key itself (it names itself)
        f.write(json.dumps({"kind": "claim", "key": "dl-old",
                            "title": "dl-old claimed"}) + "\n")
    if sorted(go()) != ["dl-lim", "dl-old"]:
        fails.append("FAIL own row counted as a card")
    # unreadable titles: nothing filed
    os.environ["P0_STEP_TITLES_CMD"] = "false"
    os.unlink(claims + ".carded")
    if go():
        fails.append("FAIL filed with unreadable titles")
    for x in fails:
        print(x)
    if not fails:
        print("PASS user key gets one card; others none")
    return 1 if fails else 0


d = tempfile.mkdtemp()
try:
    sys.exit(run(d))
finally:
    shutil.rmtree(d, ignore_errors=True)
