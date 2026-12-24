#!/bin/bash
# Test for the clock user job role-agent-planner (#2611): every 30 min (2 ticks),
# flock -n and python3 -I --apply kept, the job runs the script from the
# role-agents dir and refuses to overlap, old units gone and retired.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 2 ticks (30 min)" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"every\"]==2 else 1)' '$J/role-agent-planner.json'"
chk "job is executable" "[ -x '$J/role-agent-planner' ]"
chk "job keeps flock -n on the old lock" "grep -q 'flock -n .*role-agent-planner-run.lock' '$J/role-agent-planner'"
chk "job keeps python3 -I and --apply" \
  "grep -q 'usr/bin/python3 -I .*refill-backlog-from-plans.py.* --apply' '$J/role-agent-planner'"
chk "job keeps the service PATH" "grep -q 'PATH=\"\$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin\"' '$J/role-agent-planner'"
chk "old service deleted" "[ ! -e '$D/modules/claude/role-agents/role-agent-planner.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/claude/role-agents/role-agent-planner.timer' ]"
chk "retired-units.d file names it" \
  "grep -q '^role-agent-planner clock 2611\$' '$D/modules/claude/continuous-work/retired-units.d/role-agent-planner'"
mkdir -p "$T/modules/clock/user-jobs.d" "$T/modules/claude/role-agents" "$T/home"
cp "$J/role-agent-planner" "$T/modules/clock/user-jobs.d/"
printf 'import os,sys\nopen("%s/calls","a").write("x"+" ".join(sys.argv[1:])+" "+os.getcwd().split("/")[-1])\n' "$T" >"$T/modules/claude/role-agents/refill-backlog-from-plans.py"
K=$T/modules/clock/user-jobs.d/role-agent-planner
chk "job runs the planner with --apply in the role-agents dir" \
  "HOME='$T/home' '$K' && [ \"\$(cat '$T/calls')\" = 'x--apply role-agents' ]"
chk "second run while locked does not run it" \
  "(flock -n 9 || exit 1; HOME='$T/home' '$K'; true) 9>'$T/home/.cache/role-agent-planner-run.lock' && [ \"\$(cat '$T/calls')\" = 'x--apply role-agents' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^role-agent-planner'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
