#!/usr/bin/env python3
"""#4797: session facts name a user key with no card after 60 min.
Run: python3 -I tests/runner/test_user_key_facts.py"""
import atexit
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "..", "modules", "claude",
                      "continuous-work", "user-key-facts.py")
d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
now = time.time()
feed = os.path.join(d, "feed.jsonl")
with open(feed, "w") as f:
    for k, m in (("dl-old", 75), ("dl-new", 30)):
        f.write(json.dumps({"kind": "delegate", "key": k, "priority": "user",
                            "title": k, "t": now - m * 60}) + "\n")
with open(os.path.join(d, "planner-feed.path"), "w") as f:
    f.write(feed + "\n")
out = subprocess.run([sys.executable, "-I", SCRIPT, d], capture_output=True,
                     text=True, timeout=30).stdout
fails = []
if "user key no card: dl-old 75 min" not in out:
    fails.append("FAIL old key missing: %r" % out)
if "dl-new" in out:
    fails.append("FAIL 30 min key named: %r" % out)
empty = subprocess.run([sys.executable, "-I", SCRIPT, d + "/none"],
                       capture_output=True, text=True, timeout=30)
if empty.stdout or empty.returncode:
    fails.append("FAIL missing state not silent")
print("\n".join(fails) or "ok")
sys.exit(1 if fails else 0)
