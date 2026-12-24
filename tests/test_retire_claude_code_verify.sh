#!/bin/bash
# Test (#2579, part of #1728): the old claude-code-verify.timer is
# listed as retired, and checks.conf still runs the check.
set -u
D=${D:-$(cd "$(dirname "$0")/.." && pwd)}
F=$D/modules/claude/continuous-work/retired-units.d/claude-code-verify
fail=0
grep -qx 'claude-code-verify checks.conf 1870' "$F" 2>/dev/null \
  && echo "ok: old timer is retired" \
  || { echo "FAIL: retire line missing in $F"; fail=1; }
grep -q '^claude-code-verify ' \
  "$D/modules/monitoring/health-checks/checks.conf" \
  && echo "ok: health-checks runs it" \
  || { echo "FAIL: checks.conf has no active claude-code-verify line"; fail=1; }
exit $fail
