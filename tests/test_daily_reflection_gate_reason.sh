#!/bin/bash
# #4563, RCA 0124: a refused card body keeps the gate's reason in the
# Not filed line, and claim-gate.log records the reasons.
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/state"
export STATE_DIR="$T/state"
python3 -I - "$R" "$T/state" <<'P'
import importlib.util, io, sys, contextlib
r, st = sys.argv[1], sys.argv[2]
sys.path.insert(0, r + "/tools")
import claim_gate
sp = importlib.util.spec_from_file_location(
    "pdr", r + "/modules/claude/daily-reflection/"
    "post-daily-reflection.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
claim_gate.check = lambda t, p: ["no Evidence entry for a number: 41%"]
err = io.StringIO()
try:
    with contextlib.redirect_stderr(err):
        claim_gate.require("body 41%", "t")
except SystemExit:
    pass
line = m.gate_reason(err.getvalue())
fails = 0
def ok(n, c):
    global fails
    print(("ok   " if c else "FAIL ") + n); fails += not c
ok("header kept", "refused by the evidence gate (#1607):" in line)
ok("reason named", "no Evidence entry for a number: 41%" in line)
ok("one line", "\n" not in line)
ok("plain stderr still first line", m.gate_reason("boom\nmore") == "boom")
ok("log has reason",
   "no Evidence entry" in open(st + "/claim-gate.log").read())
sys.exit(1 if fails else 0)
P
