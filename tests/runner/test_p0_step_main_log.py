#!/usr/bin/env python3
"""pick skips keys named in the main log (#3668, part of #1728)."""
import json
import os
import shutil
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "..", "modules", "runner"))
import p0_step  # noqa: E402

FAILS = []


def check(name, ok, got):
    print(("PASS  " if ok else "FAIL  ") + name)
    if not ok:
        print("      got: %r" % (got,))
        FAILS.append(name)


def pick(d, log_text, log_path="log"):
    feed = os.path.join(d, "feed")
    with open(feed, "w") as f:
        for k in ("dl-a1", "dl-b2", "dl-c3"):
            f.write(json.dumps({"key": k, "kind": "delegate", "fact": "f"}) + "\n")
    claims = os.path.join(d, "claims-%s" % abs(hash(log_text)))
    lp = os.path.join(d, log_path)
    if log_text is not None:
        with open(lp, "w") as f:
            f.write(log_text)
    got = p0_step.pick(["w1", "w2", "w3"], feed, claims,
                       os.path.join(d, "none"), 3600, 1000, lp)
    return [k for _, k in got]


def main():
    d = tempfile.mkdtemp()
    try:
        got = pick(d, "#1 fix x\n#3578 Skip dl-b2 now\n")
        check("1 named key skipped, other two picked",
              got == ["dl-a1", "dl-c3"], got)
        got = pick(d, None, "missing-log")
        check("2 missing main log: no skip, no crash",
              got == ["dl-a1", "dl-b2", "dl-c3"], got)
        got = pick(d, "#9 handle dl-b2x and xdl-b2y\n")
        check("3 key only inside another word: plain substring match "
              "skips it (keys are unique ids)", got == ["dl-a1", "dl-c3"], got)
        got = pick(d, "#9 unrelated dl-zz\n")
        check("4 log naming no key skips nothing", len(got) == 3, got)
    finally:
        shutil.rmtree(d, ignore_errors=True)
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
