#!/bin/bash
# Tests for modules/clock/tick.py (#1762): unit tests, E1 scenarios on the stub,
# and the no-idempotency-key mutation (the scenario must fail).
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/clock/test_tick.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
for s in clock-reminders clock-reminders-jump; do
    out=$(tests/harness/run-scenario "$s"); rc=$?
    echo "$s: rc=$rc $out"
    if [ $rc = 77 ]; then continue; fi
    [ $rc = 0 ] || fails=$((fails + 1))
done
out=$(tools/run-mutation modules/clock/tick.py 'key="deadline-%s-%d" % (did, pct))
    if t == 1.0' 'key=None)
    if t == 1.0' -- tests/harness/run-scenario clock-reminders 2>&1 | head -n 1)
echo "mutation no key: $out"
case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
[ $fails = 0 ] && echo "ok: clock tick tests" || echo "FAIL: $fails"
exit $((fails > 0))
