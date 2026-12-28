#!/usr/bin/env python3
"""A key claimed P0_STEP_MAX_CLAIMS times with no post is retired
(#3735, part of #1728)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

P = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                 "..", "..", "modules", "runner", "p0_step.py")


def pick(d, mx=None):
    env = dict(os.environ, P0_STEP_LEASE_S="1")
    if mx:
        env["P0_STEP_MAX_CLAIMS"] = str(mx)
    r = subprocess.run(
        [sys.executable, "-I", P, "pick", "--workers", "w1",
         "--feed", d + "/feed", "--claims", d + "/claims"],
        capture_output=True, text=True, env=env)
    time.sleep(1.2)
    return r.stdout.strip(), r.stderr.strip()


def mk(keys):
    d = tempfile.mkdtemp()
    with open(d + "/feed", "w") as f:
        for k in keys:
            f.write(json.dumps({"kind": "delegate", "key": k}) + "\n")
    return d


def main():
    fails = []
    dirs = []

    def case(keys, mx, expect):
        d = mk(keys)
        dirs.append(d)
        for i, (out, err) in enumerate(expect):
            o, e = pick(d, mx)
            if o != out or (err not in e):
                fails.append("FAIL %r pick %d: %r %r" % (keys, i + 1, o, e))

    msg = "p0_step: k1 retired after 2 claims"
    case(["k1"], None, [("w1 k1", ""), ("w1 k1", ""), ("", msg)])
    case(["k1"], 3, [("w1 k1", "")] * 3)
    case(["k1", "k2"], None, [("w1 k1", ""), ("w1 k1", ""), ("w1 k2", msg)])
    for d in dirs:
        shutil.rmtree(d, ignore_errors=True)
    for m in fails:
        print(m)
    print("FAIL" if fails else "PASS: p0 step reissue cap")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
