#!/bin/bash
# Test (#2577, part of #1728): the old check-app-from-other-host.timer
# is listed as retired (its check is a line in health-checks).
set -u
D=${D:-$(cd "$(dirname "$0")/.." && pwd)}
F=$D/modules/claude/continuous-work/retired-units.d/check-app-from-other-host
fail=0
grep -qx 'check-app-from-other-host health-checks 1728' "$F" 2>/dev/null \
  && echo "ok: old timer is retired" \
  || { echo "FAIL: retire line missing in $F"; fail=1; }
grep -q '^app-from-other-host .*check-app-from-other-host.sh' \
  "$D/modules/monitoring/health-checks/checks.conf" \
  && echo "ok: health-checks runs it" \
  || { echo "FAIL: checks.conf has no app-from-other-host line"; fail=1; }
exit $fail
