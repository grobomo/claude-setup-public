#!/bin/bash
# Test for the clock user job claude-flow (#2581): manifest, job runs
# tools/flow-line tick, old timer retired, job listed by jobs.py.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs-fast.d"}
R=${R:-"$D/modules/claude/continuous-work/retired-units.d/claude-flow"}
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 5, timeout 10" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=5,timeout=10) else 1)' '$J/claude-flow.json'"
chk "job is executable" "[ -x '$J/claude-flow' ]"
chk "job runs tools/flow-line tick" "grep -q 'tools/flow-line\" tick' '$J/claude-flow'"
chk "job sets FLOW_ACTIONS_DIR to an existing dir" \
  "grep -q 'FLOW_ACTIONS_DIR=\"\$root/modules/claude/continuous-work/flow-actions\"' '$J/claude-flow' && [ -d '$D/modules/claude/continuous-work/flow-actions' ]"
chk "target exists" "[ -f '$D/tools/flow-line' ]"
chk "old timer in retired-units.d/claude-flow" "grep -qx 'claude-flow clock 1728' '$R'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^claude-flow'"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\necho "$@" > "%s/args"\n' "$T" > "$T/fake-run"
printf '#!/bin/sh\nexit "${FAKE_ACTIVE:-1}"\n' > "$T/fake-ctl"
chmod +x "$T/fake-run" "$T/fake-ctl"
SYSTEMD_RUN=$T/fake-run SYSTEMCTL=$T/fake-ctl "$J/claude-flow" >/dev/null
chk "(a) launch calls systemd-run with --pass" "grep -q -- '--pass' '$T/args' && grep -q 'claude-flow-pass' '$T/args'"
rm -f "$T/args"
O=$(FAKE_ACTIVE=0 SYSTEMD_RUN=$T/fake-run SYSTEMCTL=$T/fake-ctl "$J/claude-flow") && rc=0 || rc=1
chk "(b) active unit: skipped, still running, exit 0" "[ $rc = 0 ] && [ '$O' = 'claude-flow: skipped, still running' ] && [ ! -e '$T/args' ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
