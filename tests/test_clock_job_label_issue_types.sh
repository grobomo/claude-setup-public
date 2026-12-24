#!/bin/bash
# Test for the clock user job label-issue-types (#2526): manifest,
# env loading, the command it runs, old unit pair gone, jobs.py lists it.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 4, timeout 120" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=4,timeout=120) else 1)' '$J/label-issue-types.json'"
chk "job is executable" "[ -x '$J/label-issue-types' ]"
chk "not left in root jobs.d" "[ ! -e '$D/modules/clock/jobs.d/label-issue-types' ]"
chk "old timer deleted" "[ ! -e '$D/modules/claude/daily-reflection/label-issue-types.timer' ]"
chk "old service deleted" "[ ! -e '$D/modules/claude/daily-reflection/label-issue-types.service' ]"
chk "old timer in retired-units.d" "grep -qx 'label-issue-types cleanups.timer 2526' '$D/modules/claude/continuous-work/retired-units.d/label-issue-types'"
chk "no env, no repo: exit 0" "env -u REFLECTION_REPO REFLECTION_ENV='$T/none' bash '$J/label-issue-types' >/dev/null 2>&1"
mkdir -p "$T/bin" "$T/jd"
printf '#!/bin/sh\necho "$@" > %s/args\n' "$T" > "$T/bin/python3"
chmod +x "$T/bin/python3"
echo 'REFLECTION_REPO=o/r' > "$T/env"
sed "s|^PATH=.*|PATH=$T/bin:/usr/bin:/bin|" "$J/label-issue-types" > "$T/jd/job"
REFLECTION_ENV="$T/env" bash "$T/jd/job" >/dev/null 2>&1
chk "job runs script with the repo from the env file" \
  "grep -q 'label-issue-types.py o/r --max 300\$' '$T/args'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^label-issue-types'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
