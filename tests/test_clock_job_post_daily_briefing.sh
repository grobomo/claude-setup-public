#!/bin/bash
# Test for the clock user job post-daily-briefing (#2569): daily 10:00
# Chicago manifest, job runs tools/post-daily-briefing, old units gone,
# the slot fires once a day in a fixture run.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: daily 10:00 Chicago, timeout 300" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(at=\"10:00\",tz=\"America/Chicago\",timeout=300) else 1)' '$J/post-daily-briefing.json'"
chk "job is executable" "[ -x '$J/post-daily-briefing' ]"
chk "job runs tools/post-daily-briefing" "grep -q 'tools/post-daily-briefing' '$J/post-daily-briefing'"
chk "target exists" "[ -x '$D/tools/post-daily-briefing' ]"
chk "old timer deleted" "[ ! -e '$D/modules/briefing/units/post-daily-briefing.timer' ]"
chk "old service deleted" "[ ! -e '$D/modules/briefing/units/post-daily-briefing.service' ]"
chk "old timer in retired-units.d/post-daily-briefing" "grep -qx 'post-daily-briefing cleanups.timer 2569' '$D/modules/claude/continuous-work/retired-units.d/post-daily-briefing'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^post-daily-briefing.*at=10:00 America/Chicago'"
chk "installer no longer enables a timer" "! grep -q 'enable --now' '$D/modules/briefing/install-briefing-timer.sh'"
# fixture: real manifest + stub job; 09:59 no run, 10:00 and 10:30 Chicago -> one run
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/j" "$T/s"
cp "$J/post-daily-briefing.json" "$T/j/"
printf '#!/bin/sh\necho x >>"%s/runs"\n' "$T" >"$T/j/post-daily-briefing"; chmod +x "$T/j/post-daily-briefing"
tick() { python3 -I -c 'import sys,datetime as d; sys.path.insert(0,sys.argv[1]); import jobs
z=d.timezone(d.timedelta(hours=-6)); t=d.datetime(2026,1,15,int(sys.argv[4]),int(sys.argv[5]),tzinfo=z)
jobs.run_due(jobs.StderrHub(),sys.argv[2],sys.argv[3],now=t)' "$D/modules/clock" "$T/j" "$T/s" "$1" "$2"; }
tick 9 59; chk "09:59 Chicago: not run" "[ ! -e '$T/runs' ]"
tick 10 0; tick 10 30; tick 18 0
chk "10:00 fires once a day" "[ \"\$(wc -l <'$T/runs')\" = 1 ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
