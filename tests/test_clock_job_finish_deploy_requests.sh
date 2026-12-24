#!/bin/bash
# Test for the clock user job finish-deploy-requests (#2529): manifest every tick,
# the job keeps flock -n and --latest, the old unit pair is gone, a second
# tick while the lock is held exits 0 without running the tool.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 1, timeout 60" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m==dict(every=1,timeout=60) else 1)' '$J/finish-deploy-requests.json'"
chk "job is executable" "[ -x '$J/finish-deploy-requests' ]"
chk "job keeps flock -n" "grep -Eq 'flock -n( -E 0)? .*finish-deploy-requests-run.lock' '$J/finish-deploy-requests'"
chk "job keeps --latest" "grep -q 'tools/finish-deploy-requests\" --latest' '$J/finish-deploy-requests'"
chk "job target exists" "[ -x '$D/tools/finish-deploy-requests' ]"
chk "old service deleted" "[ ! -e '$D/modules/claude/role-agents/finish-deploy-requests.service' ]"
chk "old timer deleted" "[ ! -e '$D/modules/claude/role-agents/finish-deploy-requests.timer' ]"
chk "old units in retired-units.d" "grep -q '^finish-deploy-requests ' '$D/modules/claude/continuous-work/retired-units.d/finish-deploy-requests'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^finish-deploy-requests'"
# Run the job against a copy of the tree whose tool only records its call.
mkdir -p "$T/r/modules/clock/user-jobs.d" "$T/r/tools" "$T/home"
cp "$J/finish-deploy-requests" "$T/r/modules/clock/user-jobs.d/"
printf '#!/bin/bash\necho "ran $*" >> "%s/calls"\n' "$T" > "$T/r/tools/finish-deploy-requests"
chmod +x "$T/r/tools/finish-deploy-requests"
chk "job passes --latest to the tool" \
  "HOME='$T/home' '$T/r/modules/clock/user-jobs.d/finish-deploy-requests' && grep -qx 'ran --latest' '$T/calls'"
: >"$T/calls"
# Hold the lock in this shell, then tick: no background job, no sleep.
mkdir -p "$T/home/.cache"
exec 9>"$T/home/.cache/finish-deploy-requests-run.lock"; flock -n 9
chk "tick while a run holds the lock: exit 0" \
  "HOME='$T/home' '$T/r/modules/clock/user-jobs.d/finish-deploy-requests'"
chk "tick while a run holds the lock: tool not started" "[ \$(wc -l < '$T/calls') = 0 ]"
exec 9>&-
echo "passed $P, failed $F"
[ "$F" = 0 ]
