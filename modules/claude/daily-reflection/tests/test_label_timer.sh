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
grep -q 'label-issue-types.py ${REFLECTION_REPO} --max 300$' \
  "$D/label-issue-types.service" \
  && ok "service runs script" || bad "service ExecStart"
grep -q 'enable --now label-issue-types.timer' "$D/install-daily-reflection.sh" \
  && grep -q 'label-issue-types.service' \
  "$D/install-daily-reflection.sh" \
  && ok "installer handles both" || bad "installer misses units"
if command -v systemd-analyze >/dev/null 2>&1; then
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  cp "$D"/label-issue-types.* "$T/"
  RC=0
  O=$(systemd-analyze verify "$T/label-issue-types.timer" \
    "$T/label-issue-types.service" 2>&1) || RC=$?
  rm -rf "$T"
  # Judge only lines about our units: a real unit error
  # names the file; host noise (CI's systemd) does not.
  # Drop the known missing-path warnings (the unit points
  # at the installed copy, absent in a test dir).
  R=$(echo "$O" | grep 'label-issue-types' | grep -v -i \
    -e 'is not executable: No such file' \
    -e 'Failed to .*No such file' || true)
  if [ -n "$R" ] || { [ "$RC" -ne 0 ] && [ -z "$O" ]; }; then
    echo "$O"; bad "systemd-analyze verify (rc=$RC): $(echo "${R:-$O}" | head -n 1)"
  else ok "systemd-analyze verify"; fi
else echo "skip systemd-analyze not found"; fi
exit $F
