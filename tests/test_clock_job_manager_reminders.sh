#!/bin/bash
# Test for the clock job manager-reminders (#2527): the manifest is
# every tick with timeout 60, the job execs tools/file-manager-reminders,
# the old unit pair is gone, and a tick of the job runs the tool offline.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$D/modules/claude/continuous-work/retired-units.d/manager-reminders
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest exists" "[ -f '$J/manager-reminders.json' ]"
chk "retired line manager-reminders" "grep -qx 'manager-reminders cleanups.timer 2527' $R"
chk "manifest: every 1, timeout 60" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=1,timeout=60) else 1)' '$J/manager-reminders.json'"
chk "job is executable" "[ -x '$J/manager-reminders' ]"
chk "job execs the tool" "grep -q '^exec .*tools/file-manager-reminders' '$J/manager-reminders'"
chk "job target exists" "[ -x '$J/../../../tools/file-manager-reminders' ]"
chk "old service deleted" "[ ! -e '$D/modules/system/manager-reminders.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/system/manager-reminders.timer' ]"
: >"$T/conf"
chk "job runs offline with an empty config, exit 0" \
  "REMINDERS_CONF=$T/conf REMINDERS_STATE=$T/st.json REMINDERS_LOG=$T/log BOARD_CMD=/bin/false '$J/manager-reminders' >$T/out 2>&1"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^manager-reminders'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
