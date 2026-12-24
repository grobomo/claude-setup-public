#!/bin/bash
# Test for the clock user job alarm-agent (#2599): every=1 (15 min),
# flock kept, dry-run env set, the job runs the agent (stub in a temp
# copy) and refuses to overlap, old units gone and retired.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 1" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"every\"]==1 else 1)' '$J/alarm-agent.json'"
chk "job is executable" "[ -x '$J/alarm-agent' ]"
chk "job keeps the flock -n lock" "grep -q 'flock -n .*alarm-agent-run.lock' '$J/alarm-agent'"
chk "job keeps the dry run" "grep -qx 'export ALARM_AGENT_FILE=0' '$J/alarm-agent'"
chk "old service deleted" "[ ! -e '$D/modules/claude/alarm-agent/alarm-agent.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/claude/alarm-agent/alarm-agent.timer' ]"
chk "retired-units.d file names it" \
  "grep -q '^alarm-agent ' '$D/modules/claude/continuous-work/retired-units.d/alarm-agent'"
mkdir -p "$T/modules/clock/user-jobs.d" "$T/modules/claude/alarm-agent" "$T/home"
cp "$J/alarm-agent" "$T/modules/clock/user-jobs.d/"
printf 'import os,sys\nopen("%s/calls","a").write("x"+os.environ["ALARM_AGENT_FILE"])\nif len(sys.argv)>1: pass\n' "$T" >"$T/modules/claude/alarm-agent/run-alarm-agent.py"
chk "job runs the agent with filing off" \
  "HOME='$T/home' '$T/modules/clock/user-jobs.d/alarm-agent' && [ \"\$(cat '$T/calls')\" = x0 ]"
chk "second run while locked does not run the agent" \
  "(flock -n 9 || exit 1; HOME='$T/home' '$T/modules/clock/user-jobs.d/alarm-agent'; true) 9>'$T/home/.cache/alarm-agent-run.lock' && [ \"\$(cat '$T/calls')\" = x0 ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^alarm-agent'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
