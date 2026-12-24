#!/bin/bash
# Test (#2524): send-push-subs runs as a clock job
# every 4 ticks; its old hourly timer is gone.
cd "$(dirname "$0")/.." || exit 1
J=modules/clock/jobs.d/send-push-subs
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
[ -x "$J" ] && ok "job is executable" || bad "job missing or not executable"
grep -q 'deadman/send-push-subs"' "$J" && ok "job execs the sender" || bad "job does not exec the sender"
python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m=={"every":4,"timeout":60} else 1)' "$J.json" 2>/dev/null && ok "manifest every 4, timeout 60" || bad "manifest missing or wrong"
[ ! -e modules/deadman/send-push-subs.timer ] && ok "old timer gone" || bad "old timer still there"
grep -q 'send-push-subs.service' modules/deadman/send-push-subs.path && [ -f modules/deadman/send-push-subs.service ] && ok ".path keeps its service" || bad ".path lost its service"
grep -qx 'send-push-subs clock 1728' modules/claude/continuous-work/retired-units.d/send-push-subs 2>/dev/null && ok "old timer in retired-units.d" || bad "retired-units.d line missing"
out=$(env -u PUSH_SUBS_FILE -u DEADMAN_SUBS_SEND_CMD "$J" 2>&1); rc=$?
[ $rc -eq 0 ] && [ -z "$out" ] && ok "unset env: silent exit 0" || bad "unset env: rc=$rc out=$out"
exit $fail
