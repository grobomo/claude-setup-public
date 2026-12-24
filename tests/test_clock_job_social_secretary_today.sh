#!/bin/bash
# Test for the clock user job social-secretary-today (#2597): daily
# 05:00 Chicago manifest, job runs build-today-list.py with the env
# file, old units gone, the slot fires once a day in a fixture run.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
N=social-secretary-today
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: daily 05:00 Chicago, timeout 300" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(at=\"05:00\",tz=\"America/Chicago\",timeout=300) else 1)' '$J/$N.json'"
chk "job is executable" "[ -x '$J/$N' ]"
chk "job runs build-today-list.py" "grep -q 'social-secretary/build-today-list.py' '$J/$N'"
chk "job reads the env file" "grep -q '.config/social-secretary/env' '$J/$N'"
chk "target exists" "[ -f '$D/modules/social-secretary/build-today-list.py' ]"
chk "old timer deleted" "[ ! -e '$D/modules/social-secretary/$N.timer' ]"
chk "old service deleted" "[ ! -e '$D/modules/social-secretary/$N.service' ]"
chk "old timer in retired-units.d" "grep -qx '$N cleanups.timer 2597' '$D/modules/claude/continuous-work/retired-units.d/$N'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^$N.*at=05:00 America/Chicago'"
# run the real job with a stub HOME: env file is read, script gets it
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/h/.config/social-secretary" "$T/h/notes" "$T/h/state"
printf 'NOTES_DIR=%s/h/notes\nSTATE_DIR=%s/h/state\n' "$T" "$T" >"$T/h/.config/social-secretary/env"
HOME="$T/h" "$J/$N" >/dev/null 2>&1
chk "job ran with env file: today.json written" "[ -s '$T/h/state/today.json' ]"
# fixture: real manifest + stub job; 04:59 no run, 05:00 and 05:30 Chicago -> one run
mkdir -p "$T/j" "$T/s"
cp "$J/$N.json" "$T/j/"
printf '#!/bin/sh\necho x >>"%s/runs"\n' "$T" >"$T/j/$N"; chmod +x "$T/j/$N"
tick() { python3 -I -c 'import sys,datetime as d; sys.path.insert(0,sys.argv[1]); import jobs
z=d.timezone(d.timedelta(hours=-6)); t=d.datetime(2026,1,15,int(sys.argv[4]),int(sys.argv[5]),tzinfo=z)
jobs.run_due(jobs.StderrHub(),sys.argv[2],sys.argv[3],now=t)' "$D/modules/clock" "$T/j" "$T/s" "$1" "$2"; }
tick 4 59; chk "04:59 Chicago: not run" "[ ! -e '$T/runs' ]"
tick 5 0; tick 5 30; tick 18 0
chk "05:00 fires once a day" "[ \"\$(wc -l <'$T/runs')\" = 1 ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
