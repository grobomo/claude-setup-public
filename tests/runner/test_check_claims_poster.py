"""#4119 part 4: check-claims names the poster in flow-claims.jsonl
only when CHECK_CLAIMS_POSTER is set, and the planner's post
subprocess sets it."""
import atexit
import json
import os
import shutil
import sys
import tempfile
from importlib.machinery import SourceFileLoader

D = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
T = tempfile.mkdtemp(prefix="t-poster-")
atexit.register(shutil.rmtree, T, True)
os.environ["CHECK_CLAIMS_STATE"] = T
os.environ.pop("CHECK_CLAIMS_POSTER", None)
cc = SourceFileLoader(
    "cc_poster", os.path.join(D, "tools", "check-claims")).load_module()
fails = []


def check(ok, name):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


def rows():
    with open(os.path.join(T, "flow-claims.jsonl")) as f:
        return [json.loads(x) for x in f if x.strip()]


os.environ["CHECK_CLAIMS_POSTER"] = "L4 planner"
cc.log_metric("allow", 1.0, 1, "")
os.environ.pop("CHECK_CLAIMS_POSTER")
cc.log_metric("allow", 1.0, 1, "")
r = rows()
check(len(r) == 2, "two rows logged")
check(r[0].get("poster") == "L4 planner", "set: row has poster")
check("poster" not in r[1], "unset: row has no poster")

# The planner's post subprocess passes the env var.
spr = SourceFileLoader(
    "spr_poster",
    os.path.join(D, "modules", "runner", "start-planner-run")).load_module()
out = os.path.join(T, "env.txt")
fake = os.path.join(T, "fake-post")
with open(fake, "w") as f:
    f.write('#!/bin/sh\nprintf %%s "$CHECK_CLAIMS_POSTER" > %s\n' % out)
os.chmod(fake, 0o755)
os.environ["PLANNER_POST_CMD"] = fake
body = os.path.join(T, "body.md")
open(body, "w").write("x\n")
code, _ = spr.post_once(1, body)
got = open(out).read() if os.path.exists(out) else ""
check(code == 0, "fake post ran")
check(got == spr.SPEAKER, "post subprocess gets CHECK_CLAIMS_POSTER")
sys.exit(1 if fails else 0)
