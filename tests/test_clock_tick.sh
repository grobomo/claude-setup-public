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
# The mutation runs on a small copy (the files the scenario reads), not on
# tools/run-mutation's copy of the whole tree: same check, a fraction of the
# CPU (#2475). The copy fails the test if the mutated line is not found once.
mt=$(mktemp -d) || exit 1
trap 'rm -rf "$mt"' EXIT
mkdir -p "$mt/modules" "$mt/tests"
cp -r modules/clock modules/hub modules/runner "$mt/modules/"
cp -r tests/harness "$mt/tests/"
MT_FILE=$mt/modules/clock/tick.py python3 -I -c '
import os
p = os.environ["MT_FILE"]
s = open(p).read()
old = "key=\"deadline-%s-%d\" % (did, pct))\n    if t == 1.0"
if s.count(old) != 1:
    raise SystemExit("mutation line not found once")
open(p, "w").write(s.replace(old, "key=None)\n    if t == 1.0", 1))
' || fails=$((fails + 1))
out=$(cd "$mt" && tests/harness/run-scenario clock-reminders >/dev/null 2>&1 && echo "NOT CAUGHT" || echo CAUGHT)
echo "mutation no key: $out"
case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
[ $fails = 0 ] && echo "ok: clock tick tests" || echo "FAIL: $fails"
exit $((fails > 0))
