#!/bin/bash
# Tests for the RCA check in tools/grade-worker-pr (#4005, decision 0277).
# Run: bash tests/test_grade_worker_pr_rca.sh [GRADER]
cd "$(dirname "$0")/.." || exit 1
X=${1:-tools/grade-worker-pr}
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
: > "$D/diff"
# g TITLE BODY [FILES]: prints the grade output
g() { printf '%s\n' "$2" > "$D/body"; printf '%s\n' "${3:-x}" > "$D/files"
  GRADE_TITLE=$1 "$X" --diff "$D/diff" --body "$D/body" --files "$D/files" 2>&1; }
t "fix title, no RCA fails" grep -q "rca FAIL" <<<"$(g '#1 Fix the timer' 'did it')"
t "bug title, no RCA fails" grep -q "rca FAIL" <<<"$(g '#1 Bug in timer' 'did it')"
t "RCA none 3 words ok" grep -q "rca ok" <<<"$(g '#1 Fix timer' 'RCA: none cosmetic typo only')"
t "RCA none short fails" grep -q "rca FAIL" <<<"$(g '#1 Fix timer' 'RCA: none')"
t "RCA file on main ok" grep -q "rca ok" <<<"$(g '#1 Fix timer' 'RCA: wiki/rca/0001-secretary-since-mark-stuck.md')"
t "RCA file in PR ok" grep -q "rca ok" <<<"$(g '#1 Fix timer' 'RCA: wiki/rca/9999-new.md' wiki/rca/9999-new.md)"
t "RCA file missing fails" grep -q "rca FAIL" <<<"$(g '#1 Fix timer' 'RCA: wiki/rca/9999-new.md')"
t "no bug word ok" grep -q "rca ok" <<<"$(g '#1 Add timer' 'did it')"
t "Review follow-up skipped" grep -q "rca ok" <<<"$(g 'Review follow-up: fix typo' 'did it')"
t "gsu-steps retire skipped" grep -q "rca ok" <<<"$(g '#1 Retire gsu-steps: fix paths' 'did it')"
exit $fail
