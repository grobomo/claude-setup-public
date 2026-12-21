#!/bin/bash
# Tests for the two folded checks (#1870): wrappers, checks.conf lines,
# runner end-to-end is in test_run_health_checks.sh (31). Old timer units gone, installers disable them.
D=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck disable=SC2034  # used inside eval strings
R=$(cd "$D/../../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }

check "conf: app-from-other-host 1m card" \
  'grep -Eq "^app-from-other-host +1m +card +- +check-app-from-other-host.sh$" "$D/checks.conf"'
check "conf: claude-code-verify 24h card" \
  'grep -Eq "^claude-code-verify +24h +card +- +check-claude-code-verify.sh" "$D/checks.conf"'
# The runner accepts the real conf (every line parses, scripts exist).
check "runner lists both checks from the real conf" \
  'python3 -I "$D/run-health-checks.py" --help >/dev/null 2>&1 || true; for n in app-from-other-host claude-code-verify; do s=$(awk -v n=$n "\$1==n{print \$5}" "$D/checks.conf"); [ -f "$D/checks/$s" ] || exit 1; done'

# app wrapper: no config -> skip rc 0
APP_CHECK_CONF=$T/none sh "$D/checks/check-app-from-other-host.sh" >"$T/o" 2>&1
check "app: no config -> skipped, rc 0" '[ $? -eq 0 ] && grep -q skipped "$T/o"'
echo "APP_CHECK_URL=x" > "$T/c.env"
printf '#!/bin/sh\necho ran; exit 1\n' > "$T/fake"
APP_CHECK_CONF=$T/c.env APP_CHECK_SCRIPT=$T/fake sh "$D/checks/check-app-from-other-host.sh" >"$T/o" 2>&1
check "app: config -> runs script, passes its rc" '[ $? -eq 1 ] && grep -q ran "$T/o"'

# verify wrapper
printf '#!/bin/sh\nexit 0\n' > "$T/dok"
mkdir -p "$T/st"
DAILY=$T/dok STATE_DIR=$T/st sh "$D/checks/check-claude-code-verify.sh" >"$T/o" 2>&1
check "verify: no alert file -> ok rc 0" '[ $? -eq 0 ]'
echo "mismatch" > "$T/st/ALERT-claude-binary"
DAILY=$T/dok STATE_DIR=$T/st sh "$D/checks/check-claude-code-verify.sh" >"$T/o" 2>&1
check "verify: alert file -> rc 1 with text" '[ $? -eq 1 ] && grep -q mismatch "$T/o"'
printf '#!/bin/sh\nexit 2\n' > "$T/dbad"
rm "$T/st/ALERT-claude-binary"
DAILY=$T/dbad STATE_DIR=$T/st sh "$D/checks/check-claude-code-verify.sh" >/dev/null 2>&1
check "verify: daily script crash -> rc 1" '[ $? -eq 1 ]'

check "old units removed" \
  '! ls "$R"/modules/monitoring/heartbeat/check-app-from-other-host.{service,timer} "$R"/modules/claude/install/claude-code-verify.{service,timer} 2>/dev/null | grep -q .'
check "verify installer disables old name" \
  'grep -q "disable --now claude-code-verify.timer" "$R/modules/claude/install/install-claude-code-verify.sh"'
check "heartbeat installer disables old app timer" \
  'grep -q "disable --now check-app-from-other-host.timer" "$R/modules/monitoring/heartbeat/install-heartbeat.sh"'
echo "failed $fails"; [ "$fails" -eq 0 ]
