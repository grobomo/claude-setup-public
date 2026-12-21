#!/bin/bash
# Tests for modules/runner/session-brief (#1773): unit tests, scenario
# manual-session (3 runs), and the mutation "ignore the mirror" (must fail).
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/runner/test_session_brief.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
out=$(tests/harness/run-scenario manual-session); rc=$?
echo "manual-session: rc=$rc"
[ $rc = 77 ] || [ $rc = 0 ] || { echo "$out"; fails=$((fails + 1)); }
out=$(tools/run-mutation modules/runner/session-brief 'm = read_mirror(os.environ.get("MIRROR_PATH", ""))' 'm = None' -- tests/harness/run-scenario manual-session 2>&1 | head -n 1)
echo "mutation ignore mirror: $out"
case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
[ $fails = 0 ] && echo "ok: session brief tests" || echo "FAIL: $fails"
exit $((fails > 0))
