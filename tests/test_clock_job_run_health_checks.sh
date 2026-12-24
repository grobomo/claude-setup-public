#!/bin/bash
# Test (#2633): the health checks run as a fast-lane clock user
# job under one lock; the old timer and service are gone.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d
H=$R/modules/monitoring/health-checks
C=$R/modules/claude/continuous-work
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/run-health-checks" ] && ok "job executable" || no "job missing"
bash -n "$J/run-health-checks" && ok "job syntax" || no "job syntax"
sed -n 2p "$J/run-health-checks" | grep -q '^# Clock user job (#' \
  && ok "line 2 header" || no "line 2 header"
if python3 -I - "$J/run-health-checks.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] == 1 and 0 < m["timeout"] <= 60 and "at" not in m, m
PY
then ok "manifest every 1"; else no "manifest wrong"; fi
grep -qx 'run-health-checks clock 2633' "$C/retired-units.d/run-health-checks" \
  && ok "retired" || no "not in retired-units.d"
[ ! -e "$H/run-health-checks.timer" ] && [ ! -e "$H/run-health-checks.service" ] \
  && ok "old units deleted" || no "old units still there"
"$R/tools/inventory-timers" --plan 2>/dev/null | grep -q 'run-health-checks' \
  && no "plan still lists the timer" || ok "plan no longer lists it"
# stub tree: systemd-run runs its command, systemctl says inactive
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home" "$T/modules/clock/user-jobs-fast.d" "$T/modules/monitoring/health-checks"
cp "$J/run-health-checks" "$T/modules/clock/user-jobs-fast.d/"
printf 'import os\nopen("%s/ran","a").write("x")\n' "$T" \
  > "$T/modules/monitoring/health-checks/run-health-checks.py"
# fake systemd-run with the real rules (#2713)
cp "$R/tests/lib/fake-systemd-run" "$T/sdr"
printf '#!/bin/bash\nexit "${STUB_ACTIVE:-3}"\n' > "$T/sc"
chmod +x "$T/sdr" "$T/sc"
run() { HOME=$T/home STUB_ARGS=$T/args STUB_PATH=$T/upath SYSTEMD_RUN=$T/sdr SYSTEMCTL=$T/sc \
  "$T/modules/clock/user-jobs-fast.d/run-health-checks" >/dev/null 2>&1; }
run; rc=$?
[ $rc = 0 ] && [ "$(cat "$T/ran" 2>/dev/null)" = x ] \
  && ok "job runs the checks" || no "checks not run (rc $rc)"
grep -q -- '--unit=run-health-checks-run' "$T/args" && grep -q -- '--no-block' "$T/args" \
  && grep -q 'flock -n' "$T/args" && grep -q RuntimeMaxSec=30min "$T/args" && ! grep -q TimeoutStartSec "$T/args" && ok "transient unit under flock, RuntimeMaxSec" || no "systemd-run options"
# lock held by a running pass: tick skipped, exit 0
rm -f "$T/ran" "$T/args"
flock "$T/home/.cache/run-health-checks-run.lock" sleep 5 & sleep 0.5
run; rc=$?
[ $rc = 0 ] && [ ! -e "$T/ran" ] && [ ! -e "$T/args" ] \
  && ok "held lock skips the tick" || no "held lock did not skip (rc $rc)"
kill %1 2>/dev/null; wait 2>/dev/null
# previous transient unit still active: skipped too
STUB_ACTIVE=0 run; rc=$?
[ $rc = 0 ] && [ ! -e "$T/ran" ] && ok "active unit skips the tick" || no "active unit not skipped"
grep -qx "$T/home/.local/bin:.*" "$T/upath" 2>/dev/null \
  && ok "unit PATH has ~/.local/bin" || no "unit PATH lacks ~/.local/bin"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
