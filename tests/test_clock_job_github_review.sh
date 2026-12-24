#!/bin/bash
# Test (#2592): the deep GitHub review is a clock user job
# (every 24 ticks = 6 h), the job runs `secretary review-due`
# (a stub in a temp copy), and the old timer is retired and gone.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
C=$D/modules/claude/continuous-work
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 24, timeout 120" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=24,timeout=120) else 1)' '$J/github-review.json'"
chk "job is executable" "[ -x '$J/github-review' ]"
chk "target exists" "[ -f '$D/tools/secretary' ]"
chk "old service deleted" "[ ! -e '$C/github-review.service' ]"
chk "old timer deleted" "[ ! -e '$C/github-review.timer' ]"
chk "installer no longer enables it" \
  "! grep -q 'secretary github-review' '$C/install-continuous-work.sh'"
chk "retired-units.d file has the line" \
  "grep -qx 'github-review clock 1728' '$C/retired-units.d/github-review'"
mkdir -p "$T/modules/clock/user-jobs.d" "$T/tools"
cp "$J/github-review" "$T/modules/clock/user-jobs.d/"
printf 'import sys\nopen("%s/calls","w").write(" ".join(sys.argv[1:]))\n' "$T" >"$T/tools/secretary"
chk "job exits 0" "'$T/modules/clock/user-jobs.d/github-review'"
chk "job called secretary with: review-due" "[ \"\$(cat '$T/calls')\" = 'review-due' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^github-review'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
