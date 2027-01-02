#!/bin/bash
# Test for the clock user job audit-manager-day (#2589): daily
# 17:30 Chicago manifest, the job loads the env file and runs
# tools/audit-manager-day (a stub in a temp copy), the old unit
# pair is gone and retired, jobs.py lists it.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: 17:30 Chicago, timeout 30 (launcher, #4966)" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(at=\"17:30\",tz=\"America/Chicago\",timeout=30) else 1)' '$J/audit-manager-day.json'"
chk "job is executable" "[ -x '$J/audit-manager-day' ]"
chk "target exists" "[ -f '$D/tools/audit-manager-day' ]"
chk "old service deleted" "[ ! -e '$D/modules/claude/audit-manager-day/audit-manager-day.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/claude/audit-manager-day/audit-manager-day.timer' ]"
chk "timer still in retire list" "grep -qx 'audit-manager-day.timer' '$D/modules/cutover/retire-timers.txt'"
chk "retired-units.d file has the line" \
  "grep -qx 'audit-manager-day clock 1728' '$D/modules/claude/continuous-work/retired-units.d/audit-manager-day'"
mkdir -p "$T/modules/clock/user-jobs.d" "$T/tools" "$T/home/.config/claude-setup"
cp "$J/audit-manager-day" "$T/modules/clock/user-jobs.d/"
printf 'import sys,os\nopen("%s/calls","w").write(os.environ.get("MANAGER_LOGIN","none"))\n' "$T" >"$T/tools/audit-manager-day"
echo 'MANAGER_LOGIN=boss' >"$T/home/.config/claude-setup/audit-manager-day.env"
printf '#!/bin/sh\necho "$@" > %s/launch\n' "$T" >"$T/sdj"; chmod +x "$T/sdj"
chk "no arg: starts detached, 600 s cap" "START_DETACHED='$T/sdj' '$T/modules/clock/user-jobs.d/audit-manager-day' && grep -q '^audit-manager-day 600 /bin/bash .*--run$' '$T/launch'"
chk "launcher did not run the tool" "[ ! -e '$T/calls' ]"
chk "job exits 0" "HOME='$T/home' '$T/modules/clock/user-jobs.d/audit-manager-day' --run"
chk "job ran the tool with the env file loaded" "[ \"\$(cat '$T/calls')\" = 'boss' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^audit-manager-day'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
