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
# tier P (reviewed, auto-approved) must not warn; a review input must
t "tier P path: no warning" bash -c '! grep -q "protected path" <<<"$1"' _ "$(g tools/worker_card.py 'Did it.')"
t "review input warns" grep -q "warning: protected path (tools/grade-worker-pr)" <<<"$(g tools/grade-worker-pr 'Did it.')"
# a checker error fails toward the warning
mkdir -p "$D/bad/tools"; cp tools/grade-worker-pr tools/review-worker-pr tools/route-start tools/*.py "$D/bad/tools/"
printf '#!/bin/sh\nexit 2\n' > "$D/bad/tools/check-protected-paths"; chmod +x "$D/bad/tools/check-protected-paths"
t "checker error warns" grep -q "warning: protected path" <<<"$(X="$D/bad/tools/grade-worker-pr" g wiki/howto/x.md 'Did it.')"
exit $fail
