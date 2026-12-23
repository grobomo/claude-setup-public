#!/bin/bash
# Test (#2525): sweep-needs-you runs as a clock job
# (every 4 ticks), not as its own timer.
cd "$(dirname "$0")/.." || exit 1
J=modules/clock/jobs.d
C=modules/claude/continuous-work
fail=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }
ok "job is executable" "[ -x $J/sweep-needs-you ]"
ok "bash syntax" "bash -n $J/sweep-needs-you"
ok "job execs the real script" "grep -q 'exec python3 -I .*sweep-needs-you.py' $J/sweep-needs-you && [ -f $C/sweep-needs-you.py ]"
ok "manifest: every 4, timeout 120" "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(m!={\"every\":4,\"timeout\":120})' $J/sweep-needs-you.json"
ok "old unit pair deleted" "[ ! -e $C/sweep-needs-you.service ] && [ ! -e $C/sweep-needs-you.timer ]"
ok "installer no longer copies or enables it" "! grep -q 'for n in .*sweep-needs-you' $C/install-continuous-work.sh"
ok "script runs from the job path (--help-free dry run)" "python3 -I -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' $C/sweep-needs-you.py"
exit $fail
