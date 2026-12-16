#!/bin/sh
# #780: hourly label timer: units parse, installer installs them.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
F=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; F=1; }
grep -q '^OnCalendar=hourly$' "$D/label-issue-types.timer" \
  && ok "timer hourly" || bad "timer not hourly"
grep -q '^RandomizedDelaySec=300$' "$D/label-issue-types.timer" \
  && ok "timer jitter" || bad "timer jitter"
grep -q 'label-issue-types.py ${REFLECTION_REPO} --max 50$' \
  "$D/label-issue-types.service" \
  && ok "service runs script" || bad "service ExecStart"
grep -q 'enable --now label-issue-types.timer' "$D/install-daily-reflection.sh" \
  && grep -q 'label-issue-types.service' \
  "$D/install-daily-reflection.sh" \
  && ok "installer handles both" || bad "installer misses units"
if command -v systemd-analyze >/dev/null 2>&1; then
  T=$(mktemp -d)
  cp "$D"/label-issue-types.* "$T/"
  O=$(systemd-analyze verify "$T/label-issue-types.timer" \
    "$T/label-issue-types.service" 2>&1 || true)
  rm -rf "$T"
  if echo "$O" | grep -i 'label-issue-types.*\(error\|invalid\|unknown\|bad\)' >/dev/null; then
    echo "$O"; bad "systemd-analyze verify"
  else ok "systemd-analyze verify"; fi
else echo "skip systemd-analyze not found"; fi
exit $F
