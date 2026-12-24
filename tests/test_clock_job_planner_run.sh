#!/bin/bash
# Test (#2620): the planner run is a clock user job; the old
# timer drafts are gone and the unit is marked retired.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d
C=$R/modules/claude/continuous-work
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/planner-run" ] && ok "job executable" || no "job missing"
bash -n "$J/planner-run" && ok "job syntax" || no "job syntax"
sed -n 2p "$J/planner-run" | grep -q '^# Clock user job (#' \
  && ok "line 2 header" || no "line 2 header"
if python3 -I - "$J/planner-run.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] == 1 and 0 < m["timeout"] <= 60, m
assert "at" not in m, m
PY
then ok "manifest every 1, timeout <= 60"; else no "manifest"; fi
grep -qx 'planner-run clock 1728' "$C/retired-units.d/planner-run" \
  && ok "retired" || no "not in retired-units.d"
U=$R/modules/runner/units
[ ! -e "$U/planner-run.timer" ] && [ ! -e "$U/planner-run.service" ] \
  && ok "unit drafts gone" || no "unit drafts still there"
# run the job on a stub tree with a stub systemd-run
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home" "$T/modules/clock/user-jobs.d" "$T/modules/runner"
cp "$J/planner-run" "$T/modules/clock/user-jobs.d/"
printf 'import sys\nopen("%s/argv","w").write(" ".join(sys.argv[1:]))\n' \
  "$T" > "$T/modules/runner/start-planner-run"
cat > "$T/sdr" <<'SDR'
#!/bin/bash
echo "$@" > "$STUB_ARGS"
while [ "${1#--}" != "$1" ]; do shift; done
exec "$@"
SDR
chmod +x "$T/sdr"
HOME=$T/home STUB_ARGS=$T/args SYSTEMD_RUN=$T/sdr \
  "$T/modules/clock/user-jobs.d/planner-run" >/dev/null 2>&1
grep -q -- '--user' "$T/args" && grep -q -- '--no-block' "$T/args" \
  && grep -q -- '--unit=planner-run-run' "$T/args" \
  && grep -q -- 'RuntimeMaxSec=1000' "$T/args" \
  && ok "detached transient unit, 1000 s cap" || no "systemd-run options"
[ "$(cat "$T/argv" 2>/dev/null)" = "--p0 1728" ] \
  && ok "starter run with --p0 1728" || no "starter args"
[ -e "$T/home/.cache/planner-run.lock" ] && ok "lock used" || no "no lock"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
