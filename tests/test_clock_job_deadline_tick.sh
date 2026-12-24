#!/bin/bash
# Test for the clock user job deadline-tick (#2582): every-tick
# manifest, the job runs `deadline_push.py tick` (a stub in a temp
# copy), the old unit pair is gone and retired, jobs.py lists it.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs-fast.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 3 (1-min lane, #2596), timeout 120" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=3,timeout=120) else 1)' '$J/deadline-tick.json'"
chk "job is executable" "[ -x '$J/deadline-tick' ]"
chk "target exists" "[ -f '$J/../../comms-app/deadline_push.py' ]"
chk "old service deleted" "[ ! -e '$D/modules/comms-app/deadline-tick.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/comms-app/deadline-tick.timer' ]"
chk "timer still in retire list" "grep -qx 'deadline-tick.timer' '$D/modules/cutover/retire-timers.txt'"
chk "retired-units.d file has the line" \
  "grep -qx 'deadline-tick clock 1728' '$D/modules/claude/continuous-work/retired-units.d/deadline-tick'"
mkdir -p "$T/modules/clock/user-jobs-fast.d" "$T/modules/comms-app"
cp "$J/deadline-tick" "$T/modules/clock/user-jobs-fast.d/"
printf 'import sys\nopen("%s/calls","w").write(" ".join(sys.argv[1:]))\n' "$T" >"$T/modules/comms-app/deadline_push.py"
chk "job exits 0" "'$T/modules/clock/user-jobs-fast.d/deadline-tick'"
chk "job called the tool with: tick" "[ \"\$(cat '$T/calls')\" = 'tick' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^deadline-tick'"
chk "fold report says done" \
  "'$D/tools/report-fold-progress' | grep -q '^deadline-tick	done'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
