#!/bin/bash
# Test for the clock user job snap-live-app (#2593): every 2 ticks
# (30 min), the job runs tools/snap-live-app (a stub in a temp copy)
# and maps its skip exit 3 to 0, the old unit pair is gone and
# retired, jobs.py lists it.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 2, timeout 300, memory 600M" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=2,timeout=300,memory_max=\"600M\") else 1)' '$J/snap-live-app.json'"
chk "job is executable" "[ -x '$J/snap-live-app' ]"
chk "target exists" "[ -f '$D/tools/snap-live-app' ]"
chk "old service deleted" "[ ! -e '$D/modules/comms-app/snap-live-app.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/comms-app/snap-live-app.timer' ]"
chk "timer still in retire list" "grep -qx 'snap-live-app.timer' '$D/modules/cutover/retire-timers.txt'"
chk "retired-units.d file has the line" \
  "grep -qx 'snap-live-app clock 1728' '$D/modules/claude/continuous-work/retired-units.d/snap-live-app'"
mkdir -p "$T/modules/clock/user-jobs.d" "$T/tools"
cp "$J/snap-live-app" "$T/modules/clock/user-jobs.d/"
stub() { printf 'import sys\nopen("%s/calls","a").write("x")\nsys.exit(%s)\n' "$T" "$1" >"$T/tools/snap-live-app"; }
stub 0
chk "job exits 0 when the tool does" "'$T/modules/clock/user-jobs.d/snap-live-app'"
chk "job ran the tool" "[ \"\$(cat '$T/calls')\" = 'x' ]"
stub 3
chk "skip exit 3 maps to 0" "'$T/modules/clock/user-jobs.d/snap-live-app'"
stub 1
chk "real failure exit 1 passes through" "! '$T/modules/clock/user-jobs.d/snap-live-app'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^snap-live-app'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
