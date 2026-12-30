#!/usr/bin/env python3
"""#4309 (part of #1728): one pick never hands out two keys whose
delegate text names the same file; the skipped key keeps its count."""
import json
import os
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "runner"))
import p0_step  # noqa: E402


def go(d, facts, workers):
    feed = os.path.join(d, "feed.jsonl")
    claims = os.path.join(d, "claims.jsonl")
    with open(feed, "w") as f:
        for k, t in facts:
            f.write(json.dumps({"kind": "delegate", "key": k,
                                "fact": t}) + "\n")
    got = p0_step.pick(workers, feed, claims, "", 100, time.time())
    with open(claims + ".counts") as f:
        return got, json.load(f)


def main():
    fails = []
    with tempfile.TemporaryDirectory() as d:
        got, c = go(d, [("a", "fix modules/x/s.py now"),
                        ("b", "also modules/x/s.py"),
                        ("c", "edit tools/other.sh")], ["w1", "w2"])
        if got != [("w1", "a"), ("w2", "c")]:
            fails.append("FAIL shared file got %r" % (got,))
        if "b" in c:
            fails.append("FAIL skipped key counted %r" % (c,))
    with tempfile.TemporaryDirectory() as d:
        got, c = go(d, [("a", "modules/x/s.py"), ("b", "tools/o.sh")],
                    ["w1", "w2"])
        if got != [("w1", "a"), ("w2", "b")]:
            fails.append("FAIL no overlap got %r" % (got,))
    for x in fails:
        print(x)
    if not fails:
        print("PASS shared-file keys split across runs")
    return 1 if fails else 0


sys.exit(main())
