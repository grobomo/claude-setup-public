#!/usr/bin/env python3
"""p0_step.py pick: user keys, then supply keys, then feed order
(#4578, part of #1728)."""
import json
import os
import subprocess
import sys
import tempfile

P = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                 "..", "..", "modules", "runner", "p0_step.py")


def pick(rows):
    with tempfile.TemporaryDirectory() as d:
        with open(d + "/feed", "w") as f:
            for r in rows:
                f.write(json.dumps(dict(r, kind="delegate")) + "\n")
        r = subprocess.run(
            [sys.executable, "-I", P, "pick", "--workers", "w1",
             "--feed", d + "/feed", "--claims", d + "/claims"],
            capture_output=True, text=True)
        return r.stdout.strip()


def main():
    plain = {"key": "dl-00000001", "title": "tidy a page"}
    plain2 = {"key": "dl-00000002", "title": "other page"}
    tag = {"key": "dl-00000003", "title": "p0-support: fix the gate"}
    named = {"key": "dl-00000004", "fact": "edit tools/route-start"}
    user = {"key": "dl-00000005", "title": "x", "priority": "user"}
    cases = (
        ("newer tagged supply before older plain", [plain, tag], tag),
        ("newer named supply before older plain", [plain, plain2, named],
         named),
        ("user key before newer supply", [plain, tag, user], user),
        ("older supply first among supply", [plain, named, tag], named),
        ("no supply: feed order", [plain, plain2], plain),
    )
    fails = 0
    for name, rows, want in cases:
        got = pick(rows)
        ok = got == "w1 " + want["key"]
        fails += not ok
        print("%s: %s (got %r)" % ("ok" if ok else "FAIL", name, got))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
