#!/usr/bin/env python3
"""p0_step.py pick hands a priority user key out first, else the
first key as before (#3868, part of #1728)."""
import json
import os
import subprocess
import sys
import tempfile

P = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                 "..", "..", "modules", "runner", "p0_step.py")
KEYS = ["dl-00000001", "dl-00000002", "dl-00000003"]


def pick(pri):
    with tempfile.TemporaryDirectory() as d:
        return _pick(d, pri)


def _pick(d, pri):
    with open(d + "/feed", "w") as f:
        for k in KEYS:
            r = {"kind": "delegate", "key": k}
            if k == pri:
                r["priority"] = "user"
            f.write(json.dumps(r) + "\n")
    r = subprocess.run(
        [sys.executable, "-I", P, "pick", "--workers", "w1",
         "--feed", d + "/feed", "--claims", d + "/claims"],
        capture_output=True, text=True)
    return r.stdout.strip()


def main():
    fails = 0
    for name, pri, want in (("priority last key", KEYS[2], KEYS[2]),
                            ("no priority row", None, KEYS[0])):
        got = pick(pri)
        ok = got == "w1 " + want
        fails += not ok
        print("%s: %s (got %r)" % ("ok" if ok else "FAIL", name, got))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
