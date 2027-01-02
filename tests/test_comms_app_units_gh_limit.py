#!/usr/bin/env python3
"""#5031: the comms-app units set GH= and must also set GH_LIMIT_DIR,
else tools/gh_limit.py turns the limiter off (no call log, no block
check, board cards copy TTL 0) and an open tab drains GraphQL."""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UNITS = ["modules/comms-app/comms-app.service",
         "modules/comms-app/comms-app-dev.service"]
HOME = "/home/u"
fails = 0
for u in UNITS:
    env = {}
    for line in open(os.path.join(ROOT, u)):
        line = line.strip()
        if line.startswith("Environment="):
            k, v = line[len("Environment="):].split("=", 1)
            env[k] = v.replace("%h", HOME)
    if "GH" not in env:
        print("FAIL %s: no GH=, test is stale" % u)
        fails += 1
        continue
    want = HOME + "/.local/state/claude-setup/gh-limit"
    if env.get("GH_LIMIT_DIR") != want:
        print("FAIL %s: GH_LIMIT_DIR=%r, want %s" % (u, env.get("GH_LIMIT_DIR"), want))
        fails += 1
        continue
    # The limiter reads this env the same way (no real state touched:
    # only import, ENABLED and DIR are read).
    code = "import sys;sys.path.insert(0,%r);import gh_limit;print(gh_limit.ENABLED,gh_limit.DIR)" % os.path.join(ROOT, "tools")
    out = subprocess.run([sys.executable, "-I", "-c", code], env=env,
                         capture_output=True, text=True).stdout.split()
    if out != ["True", want]:
        print("FAIL %s: gh_limit sees %r" % (u, out))
        fails += 1
        continue
    print("ok %s: limiter on, dir %s" % (u, want))
sys.exit(1 if fails else 0)
