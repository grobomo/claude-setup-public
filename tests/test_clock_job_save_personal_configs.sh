#!/bin/bash
# Test for the clock user job save-personal-configs (#2601):
# daily 00:00 manifest, job runs save-personal-configs.py
# with snapshot.env, old units gone, retired-units line,
# the slot fires once a day in a fixture run.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
C=$D/modules/backup/config-snapshot
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: daily 00:00, system zone, timeout 600" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(at=\"00:00\",timeout=600) else 1)' '$J/save-personal-configs.json'"
chk "job is executable" "[ -x '$J/save-personal-configs' ]"
chk "job runs the .py like the old service" \
  "grep -qF 'exec python3 -I \"\$HOME/claude-setup/modules/backup/config-snapshot/save-personal-configs.py\"' '$J/save-personal-configs'"
chk "target exists" "[ -f '$C/save-personal-configs.py' ]"
chk "old timer deleted" "[ ! -e '$C/save-personal-configs.timer' ]"
chk "old service deleted" "[ ! -e '$C/save-personal-configs.service' ]"
chk "retired-units.d line" \
  "grep -qx 'save-personal-configs cleanups.timer 2601' '$D/modules/claude/continuous-work/retired-units.d/save-personal-configs'"
chk "job listed by jobs.py at 00:00" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^save-personal-configs.*at=00:00'"
chk "installer no longer enables a timer" "! grep -q 'enable --now' '$C/install-config-snapshot.sh'"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# job exports snapshot.env and runs the .py (fake HOME, stub .py)
mkdir -p "$T/h/.config/claude-setup" "$T/h/claude-setup/modules/backup/config-snapshot"
echo 'SNAPSHOT_REPO=o/r' >"$T/h/.config/claude-setup/snapshot.env"
echo 'import os;print("repo="+os.environ.get("SNAPSHOT_REPO",""))' \
  >"$T/h/claude-setup/modules/backup/config-snapshot/save-personal-configs.py"
export out; out=$(HOME=$T/h "$J/save-personal-configs" 2>&1)
chk "job passes SNAPSHOT_REPO from snapshot.env" "[ \"\$out\" = repo=o/r ]"
# fixture: real manifest + stub job; 00:00 runs, 00:30 and
# 18:00 do not, next day 00:00 runs again (TZ=UTC)
mkdir -p "$T/j" "$T/s"
cp "$J/save-personal-configs.json" "$T/j/"
printf '#!/bin/sh\necho x >>"%s/runs"\n' "$T" >"$T/j/save-personal-configs"; chmod +x "$T/j/save-personal-configs"
tick() { TZ=UTC python3 -I -c 'import sys,datetime as d; sys.path.insert(0,sys.argv[1]); import jobs
t=d.datetime(2026,1,int(sys.argv[4]),int(sys.argv[5]),int(sys.argv[6]),tzinfo=d.timezone.utc)
jobs.run_due(jobs.StderrHub(),sys.argv[2],sys.argv[3],now=t)' "$D/modules/clock" "$T/j" "$T/s" "$1" "$2" "$3"; }
n() { [ -e "$T/runs" ] && wc -l <"$T/runs" || echo 0; }
tick 15 0 0; chk "00:00: runs" "[ \$(n) = 1 ]"
tick 15 0 30; tick 15 18 0; chk "once a day" "[ \$(n) = 1 ]"
tick 16 0 0; chk "next day 00:00: runs again" "[ \$(n) = 2 ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
