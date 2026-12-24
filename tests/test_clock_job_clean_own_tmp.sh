#!/bin/bash
# Test for the clock user job clean-own-tmp (#2545): daily manifest,
# the job runs maintenance/clean-own-tmp.sh (a fake in a temp copy),
# the old unit pair and cleanups job are gone, jobs.py lists it.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: daily at 03:00, timeout 300" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(at=\"03:00\",timeout=300) else 1)' '$J/clean-own-tmp.json'"
chk "job is executable" "[ -x '$J/clean-own-tmp' ]"
chk "target exists" "[ -f '$J/../../system/maintenance/clean-own-tmp.sh' ]"
chk "old service deleted" "[ ! -e '$D/modules/system/maintenance/clean-own-tmp.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/system/maintenance/clean-own-tmp.timer' ]"
chk "timer still in retire list" "grep -qx 'clean-own-tmp.timer' '$D/modules/cutover/retire-timers.txt'"
chk "no cleanups job left (no double run)" "! grep -q '^clean-own-tmp ' '$D/modules/monitoring/cleanups/run-cleanups.sh'"
chk "old timer in retired-units.d" "grep -qx 'clean-own-tmp cleanups.timer 2545' '$D/modules/claude/continuous-work/retired-units.d/clean-own-tmp'"
mkdir -p "$T/modules/clock/user-jobs.d" "$T/modules/system/maintenance"
cp "$J/clean-own-tmp" "$T/modules/clock/user-jobs.d/"
printf 'echo "called: $*" >"%s/calls"\n' "$T" >"$T/modules/system/maintenance/clean-own-tmp.sh"
chk "job exits 0" "'$T/modules/clock/user-jobs.d/clean-own-tmp'"
chk "job ran the script" "[ \"\$(cat '$T/calls')\" = 'called: ' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^clean-own-tmp'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
