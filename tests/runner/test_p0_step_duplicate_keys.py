#!/usr/bin/env python3
"""A repeated delegate key in the feed gives one slot (#3683, part of #1728)."""
import json
import os
import shutil
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "..", "modules", "runner"))
import p0_step  # noqa: E402


def write(path, rows):
    with open(path, "w") as f:
        for r in rows:
            f.write(json.dumps(r) + "\n")


def lines(path):
    with open(path) as f:
        return [json.loads(x) for x in f if x.strip()]


def case(d, name, rows):
    feed = os.path.join(d, name + "-feed.jsonl")
    claims = os.path.join(d, name + "-claims.jsonl")
    write(feed, rows)
    out = p0_step.pick(["w1", "w2", "w3"], feed, claims, "", 3600, 1000)
    return out, lines(claims)


def main():
    d = tempfile.mkdtemp()
    try:
        a, b = "dl-aaaa0001", "dl-aaaa0002"
        out, cl = case(d, "dup", [{"kind": "delegate", "key": a},
                                  {"kind": "delegate", "key": a},
                                  {"kind": "delegate", "key": b}])
        assert sorted(k for _, k in out) == [a, b], out
        assert len(out) == 2, out
        assert len(cl) == 2, cl
        out, cl = case(d, "mixed", [{"kind": "delegate", "key": a},
                                    {"kind": "note", "key": a},
                                    {"kind": "delegate", "key": a}])
        assert [k for _, k in out] == [a], out
        assert len(cl) == 1, cl
    finally:
        shutil.rmtree(d, ignore_errors=True)
    print("ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
