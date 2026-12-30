#!/bin/bash
# shellcheck disable=SC2016  # checks are eval strings
# A new wiki/rca page with no pain rows must fail `run-local-tests --pre-push`
# (RCA 0070, #4191): the two pain suites that check it are tagged local-only.
# Scratch repo with the real runner, the real two conf lines and the real suites.
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
R=$T/r
mkdir -p "$R"
(cd "$D" && tar cf - tools/run-local-tests tools/local-tests.d/pain-catalog-1763.conf \
  tools/local-tests.d/pain-test-rca-cases.conf tests/pain tests/harness modules/pain \
  modules/hub wiki/rca) | tar xf - -C "$R"
cd "$R" || exit 2
git init -q . && git config user.email t@x && git config user.name t
git add -A && git commit -qm base
export RUN_LOCAL_TESTS_LOCK=$T/lock RUN_LOCAL_TESTS_HELD='' HOME=$T

printf '# RCA 0099: x\n' >wiki/rca/0099-x.md
out=$(tools/run-local-tests --pre-push wiki/rca/0099-x.md 2>&1); rc=$?
t "new RCA without rows: pre-push fails" '[ $rc = 1 ]'
t "catalog suite ran and failed" 'grep -q "FAIL python3 -I tests/pain/test_catalog.py" <<<"$out"'
t "rca cases suite ran and failed" 'grep -q "FAIL python3 -I tests/pain/test_rca_cases.py" <<<"$out"'

# add the rows the way a PR does, then it passes
python3 -I - <<'P'
import re
def sub(p, old, new):
    s = open(p).read(); assert old in s, p; open(p, "w").write(s.replace(old, new, 1))
sub("modules/pain/catalog.json", '  "0068":', '  "0099": {"kind": "ci_failing", "fixes_cause": "n"},\n  "0068":')
sub("tests/pain/test_catalog.py", '    "0068": "planner",\n', '    "0068": "planner",\n    "0099": "tests",\n')
t = "x"
row = '  "0099": {"signal": {"source": "rca.0099", "kind": "ci_failing", "severity": 2, "subject": "s", "text": "%s", "evidence": "wiki/rca 0099: %s"}, "expect": {"kind": "ci_failing", "owner": "tests", "runbook": "diagnose-only"}},\n' % (t, t)
sub("tests/pain/rca-signals.json", '  "0068":', row + '  "0068":')
P
: >tests/pain/uncovered.d/0099
python3 -I tests/pain/gen_scenarios.py >/dev/null
out=$(tools/run-local-tests --pre-push wiki/rca/0099-x.md 2>&1); rc=$?
t "same RCA with rows: pre-push passes" '[ $rc = 0 ]'
[ $rc = 0 ] || echo "$out" | tail -15

t "both wiki/rca/ map lines are tagged" '[ "$(grep -h "^wiki/rca/" "$D"/tools/local-tests.d/pain-catalog-1763.conf "$D"/tools/local-tests.d/pain-test-rca-cases.conf | grep -c "# local-only$")" = 2 ]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
