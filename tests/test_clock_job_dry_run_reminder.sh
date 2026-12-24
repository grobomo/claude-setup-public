#!/bin/bash
# Test for the clock user job dry-run-reminder (#2539): daily manifest,
# the job calls `tools/dry-run-reminder due` (a fake in a temp copy),
# the old unit pair is gone, jobs.py lists it.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: daily at 09:00, timeout 120" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(at=\"09:00\",timeout=120) else 1)' '$J/dry-run-reminder.json'"
chk "job is executable" "[ -x '$J/dry-run-reminder' ]"
chk "target exists" "[ -x '$J/../../../tools/dry-run-reminder' ]"
chk "old service deleted" "[ ! -e '$D/modules/system/dry-run-reminder.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/system/dry-run-reminder.timer' ]"
chk "timer still in retire list" "grep -qx 'dry-run-reminder.timer' '$D/modules/cutover/retire-timers.txt'"
chk "retired-units.d file has the line (#2576)" \
  "grep -qx 'dry-run-reminder clock 1728' '$D/modules/claude/continuous-work/retired-units.d/dry-run-reminder'"
mkdir -p "$T/modules/clock/user-jobs.d" "$T/tools"
cp "$J/dry-run-reminder" "$T/modules/clock/user-jobs.d/"
printf '#!/bin/bash\necho "called: $*" >"%s/calls"\n' "$T" >"$T/tools/dry-run-reminder"
chmod +x "$T/tools/dry-run-reminder"
chk "job exits 0" "'$T/modules/clock/user-jobs.d/dry-run-reminder'"
chk "job called the tool with: due" "[ \"\$(cat '$T/calls')\" = 'called: due' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^dry-run-reminder'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
