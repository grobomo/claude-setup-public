#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for the protected-path warning in tools/grade-worker-pr (#2973).
# Run: bash tests/test_grade_worker_pr_protected.sh [GRADER]
cd "$(dirname "$0")/.." || exit 1
X=${1:-tools/grade-worker-pr}
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
# g PATH BODY: grade a diff that edits PATH
g() {
  printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -1 +1 @@\n-a\n+b\n' "$1" "$1" "$1" "$1" > "$D/diff"
  printf '%s\nSee #1. Lesson: none because test.\n' "$2" > "$D/body"; echo "$1" > "$D/files"
  "$X" --diff "$D/diff" --body "$D/body" --files "$D/files" 2>&1; }
t "protected path warns" grep -q "warning: protected path (tools/board)" <<<"$(g tools/board 'Did it.')"
t "line present: no warning" bash -c '! grep -q "protected path" <<<"$1"' _ "$(g tools/board "Protected path: needs the manager's OK")"
t "plain path: no warning" bash -c '! grep -q "protected path" <<<"$1"' _ "$(g wiki/howto/x.md 'Did it.')"
t "tier P only (process doc): no warning" bash -c '! grep -q "protected path" <<<"$1"' _ "$(g wiki/processes/x.md 'Did it.')"
t "tier P merge tool (grade-worker-pr) warns" grep -q "warning: protected path (tools/grade-worker-pr)" <<<"$(g tools/grade-worker-pr 'Did it.')"
t "checker error: warns (fails toward the warning)" grep -q "warning: protected path" <<<"$(CODEOWNERS_FILE=$D/none g wiki/howto/x.md 'Did it.')"
# a review-worker-pr that cannot load: the grader still warns, no traceback
mkdir "$D/bin"; cp tools/grade-worker-pr "$D/bin/"; echo 'raise SystemExit(5)' > "$D/bin/review-worker-pr"
t "review tool fails to load: warns, no crash" bash -c 'o=$(X="$1" ; "$1" --diff "$2" --body "$3" --files "$4" 2>&1); grep -q "warning: protected path (checker error" <<<"$o" && ! grep -q Traceback <<<"$o"' _ "$D/bin/grade-worker-pr" "$D/diff" "$D/body" "$D/files"
exit $fail
