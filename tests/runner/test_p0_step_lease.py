#!/usr/bin/env python3
"""An expired P0 claim frees its key and is dropped (#3651, part of #1728)."""
import json
import os
import shutil
import sys
import tempfile
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "..", "modules", "runner"))
import p0_step  # noqa: E402


def lines(path):
    with open(path) as f:
        return [json.loads(x) for x in f if x.strip()]


def main():
    d = tempfile.mkdtemp()
    try:
        return run(d)
    finally:
        shutil.rmtree(d, ignore_errors=True)


def run(d):
    feed = os.path.join(d, "feed.jsonl")
    claims = os.path.join(d, "claims.jsonl")
    now = time.time()
    with open(feed, "w") as f:
        for k in ("k1", "k2"):
            f.write(json.dumps({"kind": "delegate", "key": k}) + "\n")
    with open(claims, "w") as f:
        f.write(json.dumps({"key": "k1", "worker": "w0", "t": int(now - 7200)}) + "\n")
        f.write(json.dumps({"key": "k2", "worker": "w0", "t": int(now - 10)}) + "\n")
    got = p0_step.pick(["w1", "w2"], feed, claims, "", 3600, now)
    fails = []
    if got != [("w1", "k1")]:
        fails.append("FAIL (a) got %r" % (got,))
    rows = lines(claims)
    k1 = [c for c in rows if c["key"] == "k1"]
    k2 = [c for c in rows if c["key"] == "k2"]
    if len(k1) != 1 or k1[0]["worker"] != "w1":
        fails.append("FAIL (b) k1 rows %r" % (k1,))
    if len(k2) != 1 or k2[0]["worker"] != "w0" or k2[0]["t"] != int(now - 10):
        fails.append("FAIL (b) k2 rows %r" % (k2,))
    again = p0_step.pick(["w1", "w2"], feed, claims, "", 3600, now + 1)
    if again:
        fails.append("FAIL (c) second pick %r" % (again,))
    for m in fails:
        print(m)
    print("FAIL" if fails else "PASS: p0 step lease expiry")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
