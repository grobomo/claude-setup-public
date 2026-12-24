#!/bin/bash
# Test (#2580): secretary runs as a clock user job
# and its old timer is retired.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d
C=$R/modules/claude/continuous-work
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/secretary" ] && ok "job executable" || no "job not executable"
bash -n "$J/secretary" && ok "job syntax" || no "job syntax"
grep -q 'continuous-work/run-secretary.sh' "$J/secretary" \
  && ok "job runs wrapper" || no "job does not run wrapper"
[ -r "$C/run-secretary.sh" ] && ok "wrapper exists" || no "wrapper missing"
if python3 -I - "$J/secretary.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] == 2, m
assert 0 < m["timeout"] <= 110, m
assert "at" not in m, m
PY
then ok "manifest every=2 (1-min lane, #2596), timeout set"; else no "manifest wrong"; fi
grep -qx 'secretary clock.timer 1728' "$C/retired-units.d/secretary" \
  && ok "old timer retired" || no "retired-units.d/secretary line missing"
CLOCK_JOBS_DIR=$J python3 -I "$R/modules/clock/jobs.py" --list-jobs \
  | grep -q '^secretary' && ok "listed by jobs.py" || no "not listed"
out=$(FOLD_ROOT=$R "$R/tools/report-fold-progress" | grep '^secretary')
case $out in *done*) ok "fold report: done";; *) no "fold report: $out";; esac
[ "$fail" = 0 ]
