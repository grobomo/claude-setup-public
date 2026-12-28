#!/usr/bin/env python3
"""A posted key is offered again after PLANNER_POSTED_HOLD_S when no
card names it; 2 posted rows keep it out (#3751, part of #1728)."""
import json
import os
import shutil
import sys
import tempfile
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "..", "modules", "runner"))
import p0_step  # noqa: E402


def main():
    d = tempfile.mkdtemp()
    try:
        return run(d)
    finally:
        shutil.rmtree(d, ignore_errors=True)


def run(d):
    feed = os.path.join(d, "feed.jsonl")
    ticks = os.path.join(d, "ticks.jsonl")
    claims = os.path.join(d, "claims.jsonl")
    now = time.time()
    keys = ("k-new", "k-old", "k-carded", "k-twice")
    with open(feed, "w") as f:
        for k in keys:
            f.write(json.dumps({"kind": "delegate", "key": k}) + "\n")
        f.write(json.dumps({"kind": "card", "key": "c1",
                            "title": "k-carded: x"}) + "\n")
    rows = [("k-new", 600), ("k-old", 3660), ("k-carded", 3660),
            ("k-twice", 3660), ("k-twice", 3700)]
    with open(ticks, "w") as f:
        for k, age in rows:
            f.write(json.dumps({"t": int(now - age), "result": "posted",
                                "keys": [k]}) + "\n")
    fails = []
    os.environ.pop("PLANNER_POSTED_HOLD_S", None)
    got = p0_step.pick([], feed, claims, ticks, 3600, now, write=False)
    if got != ["k-old"]:
        fails.append("FAIL default hold: free %r, want ['k-old']" % got)
    os.environ["PLANNER_POSTED_HOLD_S"] = "7200"
    got = p0_step.pick([], feed, claims, ticks, 3600, now, write=False)
    if got:
        fails.append("FAIL env hold 7200: free %r, want []" % got)
    del os.environ["PLANNER_POSTED_HOLD_S"]
    if "PLANNER_POSTED_HOLD_S" not in (p0_step.__doc__ or ""):
        fails.append("FAIL docstring does not name PLANNER_POSTED_HOLD_S")
    for m in fails:
        print(m)
    print("FAIL" if fails else "PASS: p0 step posted hold")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
