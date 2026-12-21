#!/bin/bash
# Tests for modules/watchdog (#1788): unit tests, scenarios E5 (watchdog-two-fails) and
# E6 (watchdog-lock), repair run (#1793: unit tests, E7, E8, systemd-analyze verify) and
# the mutations (cap off; lock off; timeout codes; fail ping; marker escape).
cd "$(dirname "$0")/.." || exit 1
fails=0
for t in test_start_repair test_repair_run; do
    python3 -I tests/watchdog/$t.py 2>&1 | tail -n 3
    [ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
done
if command -v systemd-analyze >/dev/null; then
    systemd-analyze verify --man=no modules/watchdog/*.service modules/watchdog/watchdog.timer 2>&1 | grep -v "^$"
    [ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
fi
for s in watchdog-two-fails watchdog-lock repair-timeout repair-fail; do
    out=$(tests/harness/run-scenario "$s"); rc=$?
    echo "$s: rc=$rc $out"
    [ $rc = 77 ] && continue
    [ $rc = 0 ] || fails=$((fails + 1))
done
mut() {   # mut NAME FILE OLD NEW -- CMD...: the mutated copy must fail the command
    local name=$1; shift
    out=$(tools/run-mutation "$@" 2>&1 | head -n 1)
    echo "mutation $name: $out"
    case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
}
mut "cap off" modules/watchdog/start-repair 'CAP = 4' 'CAP = 10 ** 6' -- tests/harness/run-scenario watchdog-two-fails
mut "lock off" modules/watchdog/start-repair 'fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)' 'pass' -- tests/harness/run-scenario watchdog-lock
mut "timeout codes off" modules/watchdog/repair-run 'TIMEOUT_CODES = (124, 137, 143)' 'TIMEOUT_CODES = ()' -- tests/harness/run-scenario repair-timeout
mut "fail ping off" modules/watchdog/repair-run '"repair-ok" if status == "fixed" else "fail"' '"repair-ok"' -- tests/harness/run-scenario repair-fail
mut "marker escape off" modules/watchdog/repair-run '.replace(CLOSE, "</untrusted_data")' '' -- python3 -I tests/watchdog/test_repair_run.py
[ $fails = 0 ] && echo "ok: watchdog tests" || echo "FAIL: $fails"
exit $((fails > 0))
