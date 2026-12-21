#!/bin/bash
# Tests for the clock mirror and unit drafts (#1768): unit tests (E3), scenarios
# clock-24h and clock-24h-jump (E2), unit lint and OnFailure test, and two mutations.
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/clock/test_mirror.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
for s in clock-24h clock-24h-jump; do
    out=$(tests/harness/run-scenario "$s"); rc=$?
    echo "$s: rc=$rc $out"
    if [ $rc = 77 ]; then continue; fi
    [ $rc = 0 ] || fails=$((fails + 1))
done
bash tests/clock/test_onfailure.sh; rc=$?
[ $rc = 0 ] || [ $rc = 77 ] || fails=$((fails + 1))
# mutation 1: the write is not atomic (written in place) -> the reader thread test must fail
out=$(tools/run-mutation modules/clock/mirror.py 'os.replace(tmp, path)' 'os.replace(tmp, path); open(path, "w").write("{")' -- python3 -I tests/clock/test_mirror.py 2>&1 | head -n 1)
echo "mutation torn write: $out"
case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
# mutation 2: the timer is every 20 min -> the 24 h unit check must fail
out=$(tools/run-mutation modules/clock/clock.timer 'OnCalendar=*:0/15' 'OnCalendar=*:0/20' -- bash tests/clock/test_onfailure.sh 2>&1 | head -n 1)
echo "mutation timer spelling: $out"
case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
[ $fails = 0 ] && echo "ok: clock mirror tests" || echo "FAIL: $fails"
exit $((fails > 0))
