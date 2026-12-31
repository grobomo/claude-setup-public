#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for the clock user job detect-manager-wait (#4362): the job runs the
# detector with PAIN_RAISE=1, raises once per long wait, quiet with no events.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
printf '#!/bin/bash\necho "$*" >>"%s/calls"\n' "$T" >"$T/fake"; chmod +x "$T/fake"
NOW=1800000000
printf '{"type":"manager_wait","at":%s,"data":{"item":"PR9"}}\n' $((NOW-3*3600)) >"$T/ev"
run() { env PHASE5_EVENTS="$1" PAIN_CMD="$T/fake" STATE_DIR="$T/st" \
  MANAGER_WAIT_NOW=$NOW "$J/detect-manager-wait" >/dev/null; }
chk "manifest: every 1" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"every\"]==1 else 1)' '$J/detect-manager-wait.json'"
chk "(a) long wait raised once, job exit 0" \
  "run '$T/ev' && [ \"\$(wc -l <'$T/calls')\" = 1 ] && grep -q 'manager-wait:PR9' '$T/calls'"
chk "(b) second run raises nothing new" \
  "run '$T/ev' && [ \"\$(wc -l <'$T/calls')\" = 1 ]"
rm -f "$T/calls"
chk "(c) no events file: exit 0, no call" \
  "run '$T/none' && [ ! -e '$T/calls' ]"
chk "manifest: timeout 30 (clock budget is full)" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"timeout\"]==30 else 1)' '$J/detect-manager-wait.json'"
rm -f "$T/calls"; mkdir -p "$T/st2"
echo "manager-wait:PR9" >"$T/st2/detect-manager-wait-raised"
chk "(d) existing state file: subject not raised again" \
  "env PHASE5_EVENTS='$T/ev' PAIN_CMD='$T/fake' STATE_DIR='$T/st2' MANAGER_WAIT_NOW=$NOW '$J/detect-manager-wait' >/dev/null && [ ! -e '$T/calls' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^detect-manager-wait'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
