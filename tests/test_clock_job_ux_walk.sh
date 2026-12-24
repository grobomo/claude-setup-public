#!/bin/bash
# Test for the clock user job ux-walk (#2591): daily 09:00 Chicago slot,
# job exits unless Monday in Chicago, runs tools/file-ux-walk-card --weekly,
# old units gone.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: 09:00 Chicago, timeout 300" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(at=\"09:00\",tz=\"America/Chicago\",timeout=300) else 1)' '$J/ux-walk.json'"
chk "job is executable" "[ -x '$J/ux-walk' ]"
chk "job runs file-ux-walk-card --weekly" "grep -q 'tools/file-ux-walk-card\" --weekly' '$J/ux-walk'"
chk "target exists" "[ -x '$D/tools/file-ux-walk-card' ] || [ -f '$D/tools/file-ux-walk-card' ]"
chk "job limits to Monday (date +%u = 1)" "grep -q '%u)\" = 1 ' '$J/ux-walk'"
chk "old timer deleted" "[ ! -e '$D/modules/claude/continuous-work/ux-walk.timer' ]"
chk "old service deleted" "[ ! -e '$D/modules/claude/continuous-work/ux-walk.service' ]"
chk "old timer in retired-units.d/ux-walk" "grep -qx 'ux-walk cleanups.timer 2591' '$D/modules/claude/continuous-work/retired-units.d/ux-walk'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^ux-walk.*at=09:00 America/Chicago'"
# fixture: copy of the job with the tool replaced by a stub; Monday runs it, Tuesday not
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/m/modules/clock/user-jobs.d" "$T/m/tools"
cp "$J/ux-walk" "$T/m/modules/clock/user-jobs.d/"
printf '#!/bin/sh\necho "$1" >>"%s/runs"\n' "$T" >"$T/m/tools/file-ux-walk-card"
chmod +x "$T/m/tools/file-ux-walk-card"
mkdir -p "$T/h/.local/bin"; printf "#!/bin/sh\necho \"\$FAKE_DOW\"\n" >"$T/h/.local/bin/date"; chmod +x "$T/h/.local/bin/date"
HOME="$T/h" FAKE_DOW=2 "$T/m/modules/clock/user-jobs.d/ux-walk"
chk "Tuesday: not run" "[ ! -e '$T/runs' ]"
HOME="$T/h" FAKE_DOW=1 "$T/m/modules/clock/user-jobs.d/ux-walk"
chk "Monday: runs the tool with --weekly" "[ \"\$(cat '$T/runs')\" = --weekly ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
