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
  'for n in app-from-other-host claude-code-verify; do s=$(awk -v n=$n "\$1==n{print \$5}" "$D/checks.conf"); [ -f "$D/checks/$s" ] || exit 1; done'

# app wrapper gives the script a GH and a PATH with ~/.local/bin (#1897)
printf '#!/bin/sh\necho "GH=$GH PATH=$PATH"\n' > "$T/envs"
echo "APP_CHECK_URL=x" > "$T/e.env"
env -u GH PATH=/usr/bin:/bin HOME=/h APP_CHECK_CONF="$T/e.env" APP_CHECK_SCRIPT="$T/envs" sh "$D/checks/check-app-from-other-host.sh" >"$T/o" 2>&1
check "app: wrapper sets GH and PATH" 'grep -q "GH=gh PATH=/h/.local/bin:" "$T/o"'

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

# #1890: office-watchdog and watch-verify
check "conf: office-watchdog 5m card" \
  'grep -Eq "^office-watchdog +5m +card +- +check-office.sh" "$D/checks.conf"'
check "conf: watch-verify 1m card" \
  'grep -Eq "^watch-verify +1m +card +- +check-watch-verify.sh" "$D/checks.conf"'
check "both scripts exist, executable" \
  '[ -x "$D/checks/check-office.sh" ] && [ -x "$D/checks/check-watch-verify.sh" ]'
printf '#!/usr/bin/env python3\nprint("fake office")\n' > "$T/fo.py"
OFFICE_SCRIPT=$T/fo.py sh "$D/checks/check-office.sh" >"$T/o" 2>&1
check "office: script ok -> rc 0" '[ $? -eq 0 ] && grep -q "fake office" "$T/o"'
printf 'import sys\nsys.exit(3)\n' > "$T/fo.py"
OFFICE_SCRIPT=$T/fo.py sh "$D/checks/check-office.sh" >"$T/o" 2>&1
check "office: script fails -> rc 1" '[ $? -eq 1 ]'
printf 'import os\nprint("esc", os.environ.get("WATCHDOG_ESCALATE"))\n' > "$T/fo.py"
OFFICE_SCRIPT=$T/fo.py sh "$D/checks/check-office.sh" >"$T/o" 2>&1
check "office: escalation on by default" 'grep -q "esc 1" "$T/o"'
printf 'import sys\nprint("wv", sys.argv[1])\n' > "$T/wv.py"
WATCH_VERIFY=$T/wv.py sh "$D/checks/check-watch-verify.sh" >"$T/o" 2>&1
check "watch-verify: runs 'check', rc 0" '[ $? -eq 0 ] && grep -q "wv check" "$T/o"'
printf 'import sys\nsys.exit(1)\n' > "$T/wv.py"
WATCH_VERIFY=$T/wv.py sh "$D/checks/check-watch-verify.sh" >"$T/o" 2>&1
check "watch-verify: tool fails -> rc 1" '[ $? -eq 1 ]'
check "old units removed" \
  '! ls "$R"/modules/claude/office-watchdog/office-watchdog.{service,timer} "$R"/modules/comms-app/watch-verify.{service,timer} 2>/dev/null | grep -q .'
check "installer disables both old timers" \
  'L="$R/modules/claude/continuous-work/retired-units.d"; grep -q "^office-watchdog " "$L/office-watchdog" && grep -q "^watch-verify " "$L/watch-verify" && grep -q "retired-units.d" "$R/modules/claude/continuous-work/install-continuous-work.sh"'
check "renew-server-cert retired into security-checks, units gone" \
  'grep -q "^renew-server-cert security-checks.timer " "$R/modules/claude/continuous-work/retired-units.d/renew-server-cert" && ! ls "$R"/modules/network/private-ca/renew-server-cert.{service,timer} 2>/dev/null | grep -q .'
echo "failed $fails"; [ "$fails" -eq 0 ]
