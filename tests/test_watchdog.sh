#!/bin/bash
# Tests for modules/watchdog (#1788): unit tests, scenarios E5 (watchdog-two-fails) and
# E6 (watchdog-lock), and the plan's two mutations (cap off; lock off).
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/watchdog/test_start_repair.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
for s in watchdog-two-fails watchdog-lock; do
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
[ $fails = 0 ] && echo "ok: watchdog tests" || echo "FAIL: $fails"
exit $((fails > 0))
