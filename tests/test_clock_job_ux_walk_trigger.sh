#!/bin/bash
# Test for the clock user job ux-walk-trigger (#2606): every=4 (hourly),
# flock kept, off-switch env set, no-op without the role file, runs the
# trigger (stub in a temp copy) with ux arg, refuses to overlap, old
# units gone and retired.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 4 (hourly)" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"every\"]==4 else 1)' '$J/ux-walk-trigger.json'"
chk "job is executable" "[ -x '$J/ux-walk-trigger' ]"
chk "job keeps the flock -n lock" "grep -q 'flock -n .*role-agent-ux-run.lock' '$J/ux-walk-trigger'"
chk "job keeps the off switches on" "grep -qx 'export UX_WALKER_ENABLED=1' '$J/ux-walk-trigger' && grep -qx 'export UX_MAX_CARDS=3' '$J/ux-walk-trigger'"
chk "old service deleted" "[ ! -e '$D/modules/claude/continuous-work/ux-walk-trigger.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/claude/continuous-work/ux-walk-trigger.timer' ]"
chk "retired-units.d file names it" \
  "grep -q '^ux-walk-trigger ' '$D/modules/claude/continuous-work/retired-units.d/ux-walk-trigger'"
R=$T/modules/claude/role-agents
mkdir -p "$T/modules/clock/user-jobs.d" "$R" "$T/home"
cp "$J/ux-walk-trigger" "$T/modules/clock/user-jobs.d/"
cp "$D/modules/clock/start-detached-job" "$T/modules/clock/"
# Fakes (#4234): systemctl says nothing runs; systemd-run logs its args.
printf '#!/bin/sh\nexit 3\n' >"$T/fake-systemctl"
printf '#!/bin/sh\necho "$*" >>"%s/launch"\n' "$T" >"$T/fake-run"
chmod +x "$T/fake-systemctl" "$T/fake-run"
export SYSTEMCTL=$T/fake-systemctl SYSTEMD_RUN=$T/fake-run
printf 'import os,sys\nopen("%s/calls","a").write("x"+os.environ["UX_WALKER_ENABLED"]+os.environ["UX_MAX_CARDS"]+sys.argv[1])\n' "$T" >"$R/trigger-role-agent.py"
JOB=$T/modules/clock/user-jobs.d/ux-walk-trigger
chk "no role file: job is a no-op" \
  "HOME='$T/home' '$JOB' && [ ! -e '$T/calls' ]"
chk "no role file: nothing launches" \
  "HOME='$T/home' '$JOB' && [ ! -e '$T/launch' ]"
mkdir -p "$R/roles"; : >"$R/roles/ux.md"
chk "no argument: launches detached once, no walk inline" \
  "HOME='$T/home' '$JOB' && [ \"\$(wc -l <'$T/launch')\" = 1 ] && [ ! -e '$T/calls' ]"
chk "launch names the unit, MAXSEC 3000 and --run" \
  "grep -q -- '--unit=clock-ux-walk-trigger-run .*RuntimeMaxSec=3000 .*/bin/bash $JOB --run\$' '$T/launch'"
chk "--run runs the trigger with ux and env" \
  "HOME='$T/home' '$JOB' --run && [ \"\$(cat '$T/calls')\" = x13ux ]"
chk "--run while locked does not run it" \
  "(flock -n 9 || exit 1; HOME='$T/home' '$JOB' --run; true) 9>'$T/home/.cache/role-agent-ux-run.lock' && [ \"\$(cat '$T/calls')\" = x13ux ]"
chk "--run does not launch again" "[ \"\$(wc -l <'$T/launch')\" = 1 ]"
chk "manifest timeout fits a launcher (<=60)" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"timeout\"]<=60 else 1)' '$J/ux-walk-trigger.json'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^ux-walk-trigger'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
