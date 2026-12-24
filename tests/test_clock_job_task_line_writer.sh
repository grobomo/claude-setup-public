#!/bin/bash
# Test for the clock user job task-line-writer (#2590): manifest each
# cleanups run, the job runs write-task-line-from-transcript.py (a fake
# in a temp copy), the old unit pair is gone, the retired file is there.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs-fast.d"}
C=$D/modules/claude/continuous-work
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 5 min (fast lane), timeout 120" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=5,timeout=120) else 1)' '$J/task-line-writer.json'"
chk "job is executable" "[ -x '$J/task-line-writer' ]"
chk "job line runs the writer" \
  "grep -q 'python3 -I .*/write-task-line-from-transcript.py' '$J/task-line-writer'"
chk "target exists" "[ -f '$C/write-task-line-from-transcript.py' ]"
chk "old service deleted" "[ ! -e '$C/task-line-writer.service' ]"
chk "old timer deleted" "[ ! -e '$C/task-line-writer.timer' ]"
chk "installer no longer installs it" \
  "! grep -E '^ +for n in .* task-line-writer ' '$C/install-continuous-work.sh'"
chk "timer still in retire list" "grep -qx 'task-line-writer.timer' '$D/modules/cutover/retire-timers.txt'"
chk "old timer in retired-units.d" \
  "grep -qx 'task-line-writer cleanups.timer 2590' '$C/retired-units.d/task-line-writer'"
mkdir -p "$T/modules/clock/user-jobs-fast.d" "$T/modules/claude/continuous-work" "$T/bin"
cp "$J/task-line-writer" "$T/modules/clock/user-jobs-fast.d/"
printf 'import sys; open("%s/calls","w").write("called: "+" ".join(sys.argv[1:]))\n' "$T" \
  >"$T/modules/claude/continuous-work/write-task-line-from-transcript.py"
chk "job exits 0" "'$T/modules/clock/user-jobs-fast.d/task-line-writer'"
chk "job ran the script" "[ \"\$(cat '$T/calls')\" = 'called: ' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^task-line-writer'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
