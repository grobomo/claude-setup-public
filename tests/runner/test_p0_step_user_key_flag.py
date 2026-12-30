#!/usr/bin/env python3
"""#4293 (part of #1728): a user key claimed twice with no post gets a
flag on the next pick and is not offered a third time."""
import json
import os
import shutil
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "runner"))
import p0_step  # noqa: E402


def rows(path):
    try:
        with open(path) as f:
            return [json.loads(x) for x in f if x.strip()]
    except OSError:
        return []


def run(d):
    feed = os.path.join(d, "feed.jsonl")
    claims = os.path.join(d, "claims.jsonl")
    now = time.time()
    with open(feed, "w") as f:
        f.write(json.dumps({"kind": "delegate", "key": "dl-u",
                            "priority": "user"}) + "\n")
    fails = []
    for i in range(2):  # worker claims, exits with no post
        got = p0_step.pick(["w1"], feed, claims, "", 100, now + i * 1000)
        if got != [("w1", "dl-u")]:
            fails.append("FAIL claim %d got %r" % (i, got))
    for i in (2, 3):  # next picks: flag once, no re-offer
        got = p0_step.pick(["w1"], feed, claims, "", 100, now + i * 1000)
        if got:
            fails.append("FAIL pick %d re-offered %r" % (i, got))
    fl = [r for r in rows(claims + ".retired") if r["kind"] == "user-flag"]
    if len(fl) != 1 or fl[0]["key"] != "dl-u":
        fails.append("FAIL flag rows %r" % (fl,))
    if p0_step.pick([], feed, claims, "", 100, now + 9000, write=False):
        fails.append("FAIL free lists the flagged key")
    for x in fails:
        print(x)
    if not fails:
        print("PASS user key flagged, not re-offered")
    return 1 if fails else 0


d = tempfile.mkdtemp()
try:
    sys.exit(run(d))
finally:
    shutil.rmtree(d, ignore_errors=True)
