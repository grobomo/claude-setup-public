#!/bin/bash
# Test (#2587): the review agent runs as a clock user job
# under flock; the old timer and service are gone and the
# timer is on the retired list.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/brief-manager-pr" ] && ok "job executable" || no "job missing or not executable"
bash -n "$J/brief-manager-pr" && ok "job syntax" || no "job syntax"
sed -n 2p "$J/brief-manager-pr" | grep -q '^# Clock user job (#' && ok "line 2 header" || no "line 2 header"
grep -q 'flock -n' "$J/brief-manager-pr" && ok "job keeps flock" || no "job lost the flock"
if python3 -I - "$J/brief-manager-pr.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] >= 1 and m["timeout"] > 0 and "at" not in m, m
PY
then ok "manifest"; else no "manifest missing or wrong"; fi
grep -qx 'brief-manager-pr cleanups.timer 1728' "$R/modules/claude/continuous-work/retired-units.d/brief-manager-pr" \
  && ok "retired" || no "not in retired-units.d"
[ ! -e "$R/modules/review-agent/brief-manager-pr.timer" ] && [ ! -e "$R/modules/review-agent/brief-manager-pr.service" ] \
  && ok "old timer and service removed" || no "old timer or service still present"
# run the job in a copy of the tree with a stub agent
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/modules/clock/user-jobs.d" "$T/modules/review-agent" "$T/home"
cp "$J/brief-manager-pr" "$T/modules/clock/user-jobs.d/"
printf 'import sys\nopen(sys.argv[0].rsplit("/",1)[0]+"/ran","a").write("x")\n' > "$T/modules/review-agent/brief-manager-pr"
HOME=$T/home "$T/modules/clock/user-jobs.d/brief-manager-pr" >/dev/null 2>&1
[ "$(cat "$T/modules/review-agent/ran" 2>/dev/null)" = x ] && ok "job runs the agent once" || no "job did not run the agent"
# a held lock: the job exits at once and the agent does not run
rm -f "$T/modules/review-agent/ran"
( exec 9>"$T/home/.cache/brief-manager-pr.lock"; flock -n 9 && HOME=$T/home "$T/modules/clock/user-jobs.d/brief-manager-pr" >/dev/null 2>&1 )
[ ! -e "$T/modules/review-agent/ran" ] && ok "held lock skips the run" || no "ran despite the lock"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
