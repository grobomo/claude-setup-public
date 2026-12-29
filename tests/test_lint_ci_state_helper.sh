#!/bin/bash
# #3942: tools/lint-ci-state-helper refuses a raw loop over
# statusCheckRollup; the repo itself passes; ci_state.runs keeps
# only the newest run of each check name.
# shellcheck disable=SC2016,SC2129
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
L=$D/tools/lint-ci-state-helper
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
chk() {
  if eval "$2"; then echo "ok   $1"
  else echo "FAIL $1"; fail=1; fi
}
F=statusCheckRollup
printf 'for c in pr.get("%s") or []:\n    pass\n' "$F" >"$T/raw.py"
printf 'red = any(x for x in p["%s"])\n' "$F" >"$T/comp.py"
printf 'for c in ci_state.runs(pr):\n' >"$T/good.py"
printf 'for c in newest_runs(pr.get("%s")):\n' "$F" >>"$T/good.py"
printf '# for c in pr["%s"]: a comment\n' "$F" >>"$T/good.py"
printf 'f = "number,%s"\n' "$F" >>"$T/good.py"
o=$("$L" "$T/raw.py"); rc=$?
chk "raw for loop: rc 1" '[ $rc = 1 ]'
chk "raw for loop: names line 1" 'echo "$o" | grep -q "raw.py:1: raw loop"'
o=$("$L" "$T/comp.py"); rc=$?
chk "raw comprehension: rc 1" '[ $rc = 1 ]'
o=$("$L" "$T/good.py"); rc=$?
chk "helper, comment, field list: ok" '[ $rc = 0 ] && [ "$o" = ok ]'
o=$("$L"); rc=$?
chk "repo has no raw loop" '[ $rc = 0 ]'
[ $rc = 0 ] || echo "$o"
o=$(python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1])
import ci_state
r = lambda c, t: {"name": "t", "status": "COMPLETED",
                  "conclusion": c, "startedAt": t}
q = {"name": "t", "status": "QUEUED", "startedAt": ""}
s = {"context": "ci/x", "state": "FAILURE"}
a = ci_state.runs({"statusCheckRollup": [r("FAILURE", "2"), r("SUCCESS", "1")]})
b = ci_state.runs({"statusCheckRollup": [r("SUCCESS", "2"), q, s]})
print(a[0]["conclusion"], len(b), b[0]["status"], ci_state.runs(None))
' "$D/tools")
chk "newest wins, queued wins, context kept" '[ "$o" = "FAILURE 2 QUEUED []" ]'
[ $fail = 0 ] && echo PASS || exit 1
