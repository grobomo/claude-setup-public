#!/bin/bash
# #4072: quickstart-ci also runs on a clock (one weekly cron), so a
# new installer or image that breaks step 8 reaches the board before
# a customer meets it. Usage: [QS_WORKFLOW=file] (default: the real one;
# an env var, as the hermetic header drops arguments).
. "$(dirname "$0")/lib/hermetic-header.sh"
cd "$(dirname "$0")/.." || exit 1
f="${QS_WORKFLOW:-.github/workflows/quickstart-ci.yml}"
python3 -I - "$f" <<'PY'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
# PyYAML reads the key "on" as True (YAML 1.1)
on = d.get("on", d.get(True)) or {}
bad = []
s = on.get("schedule")
if not isinstance(s, list) or len(s) != 1:
    bad.append("need exactly one schedule entry")
else:
    c = str(s[0].get("cron", "")).split()
    if len(c) != 5:
        bad.append("cron needs five fields")
    else:
        if not c[0].isdigit() or c[0] == "0":
            bad.append("minute must be a number other than 0")
        if not c[4].isdigit() or not 0 <= int(c[4]) <= 7:
            bad.append("need a single day of the week")
        if c[2] != "*" or c[3] != "*":
            bad.append("day-of-month and month must be *")
paths = (on.get("pull_request") or {}).get("paths") or []
for p in ("wiki/howto/customer-quickstart.md",
          "tools/run-quickstart-blocks",
          ".github/workflows/quickstart-ci.yml"):
    if p not in paths:
        bad.append("pull_request path missing: " + p)
if "workflow_dispatch" not in on:
    bad.append("workflow_dispatch missing")
for b in bad:
    print("FAIL:", b)
print("failed", len(bad))
sys.exit(1 if bad else 0)
PY
