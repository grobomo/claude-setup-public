#!/usr/bin/env python3
"""A missing --main-log file still hands out keys (#3678, part of #1728)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "..", "modules", "runner", "p0_step.py")
FAILS = []


def check(name, ok, got):
    print(("PASS  " if ok else "FAIL  ") + name)
    if not ok:
        print("      got: %r" % (got,))
        FAILS.append(name)


def run(d, tag, log_text):
    feed = os.path.join(d, "feed")
    with open(feed, "w") as f:
        for k in ("dl-a1", "dl-b2"):
            f.write(json.dumps({"key": k, "kind": "delegate",
                                "fact": "f"}) + "\n")
    log = os.path.join(d, "log-" + tag)
    if log_text is not None:
        with open(log, "w") as f:
            f.write(log_text)
    p = subprocess.run(
        [sys.executable, "-I", SCRIPT, "pick", "--workers", "w1,w2",
         "--feed", feed, "--claims", os.path.join(d, "claims-" + tag),
         "--main-log", log], capture_output=True, text=True)
    return p.returncode, [l.split()[1] for l in p.stdout.splitlines()]


def main():
    d = tempfile.mkdtemp()
    try:
        rc, got = run(d, "missing", None)
        check("1 missing log: exit 0, both keys handed out",
              rc == 0 and got == ["dl-a1", "dl-b2"], (rc, got))
        rc, got = run(d, "present", "#5 fix dl-a1\n")
        check("2 existing log naming dl-a1: only dl-b2 handed out",
              rc == 0 and got == ["dl-b2"], (rc, got))
    finally:
        shutil.rmtree(d, ignore_errors=True)
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
