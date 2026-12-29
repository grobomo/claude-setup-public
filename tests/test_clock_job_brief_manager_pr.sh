#!/bin/bash
# Test (#2587, #4073): the review agent runs from the 1-min
# clock lane (decision 0247) as a 10 s launcher: every 5,
# timeout 10; one systemd-run with RuntimeMaxSec, MemoryMax
# and flock -n; skipped while the unit is active; no slow-lane
# copy; the old timer and service stay gone and retired.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
F=$R/modules/clock/user-jobs-fast.d
L=$F/brief-manager-pr
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$L" ] && ok "launcher executable" || no "launcher missing or not executable"
bash -n "$L" && ok "launcher syntax" || no "launcher syntax"
sed -n 2p "$L" | grep -q '^# Clock user job (#' && ok "line 2 header" || no "line 2 header"
if python3 -I - "$F/brief-manager-pr.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m.get("every") == 5 and m.get("timeout") == 10 and "at" not in m, m
PY
then ok "fast manifest every 5, timeout 10"; else no "fast manifest wrong"; fi
left=$(compgen -G "$R/modules/clock/user-jobs.d/brief-manager-pr*")
[ -z "$left" ] && ok "slow lane has no copy" || no "slow lane still has: $left"
grep -qx 'brief-manager-pr cleanups.timer 1728' "$R/modules/claude/continuous-work/retired-units.d/brief-manager-pr" \
  && ok "retired" || no "not in retired-units.d"
[ ! -e "$R/modules/review-agent/brief-manager-pr.timer" ] && [ ! -e "$R/modules/review-agent/brief-manager-pr.service" ] \
  && ok "old timer and service removed" || no "old timer or service still present"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home"
printf '#!/bin/sh\necho "$@" >> "%s/run.log"\n' "$T" > "$T/run"
printf '#!/bin/sh\necho "$@" >> "%s/ctl.log"\necho "$CTL_STATE"\n[ "$CTL_STATE" = active ]\n' "$T" > "$T/ctl"
chmod +x "$T/run" "$T/ctl"
go() { HOME=$T/home SYSTEMD_RUN=$T/run SYSTEMCTL=$T/ctl CLOCK_STATE_DIR=$T/st CTL_STATE=$1 bash "$L" >/dev/null 2>&1; }
go inactive; rc=$?
[ $rc = 0 ] && ok "inactive: exit 0" || no "inactive: exit $rc"
[ "$(wc -l < "$T/run.log" 2>/dev/null)" = 1 ] && ok "one systemd-run call" || no "systemd-run calls: $(cat "$T/run.log" 2>/dev/null)"
a=$(cat "$T/run.log" 2>/dev/null)
for w in RuntimeMaxSec=300 MemoryMax=2G "--unit=brief-manager-pr-run" "flock -n $T/home/.cache/brief-manager-pr.lock" "modules/review-agent/brief-manager-pr"; do
  case $a in *"$w"*) ok "passes $w" ;; *) no "missing $w" ;; esac
done
for s in active activating deactivating; do
  rm -f "$T/run.log"; go $s; rc=$?
  [ $rc = 0 ] && [ ! -e "$T/run.log" ] && ok "$s: skip, no call" || no "$s: rc $rc or called"
done
rm -f "$T/run.log" "$T/ctl.log"; go failed
grep -q 'reset-failed brief-manager-pr-run.service' "$T/ctl.log" && [ -e "$T/run.log" ] \
  && ok "failed: reset-failed, then start" || no "failed unit not reset"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
