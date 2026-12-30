#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for the new-root-file warning in tools/grade-worker-pr (#1844).
# Run: bash tests/test_grade_worker_pr_root_file.sh [GRADER]
cd "$(dirname "$0")/.." || exit 1
X=${1:-tools/grade-worker-pr}
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
# g PATH [OLD]: grade a diff that adds PATH (or edits it when OLD=edit)
g() {
  if [ "$2" = edit ]; then printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -1 +1 @@\n-a\n+b\n' "$1" "$1" "$1" "$1" > "$D/diff"
  else printf 'diff --git a/%s b/%s\nnew file mode 100644\n--- /dev/null\n+++ b/%s\n@@ -0,0 +1 @@\n+a\n' "$1" "$1" "$1" > "$D/diff"; fi
  echo "Did it. See #1. Lesson: none because test." > "$D/body"; echo "$1" > "$D/files"
  "$X" --diff "$D/diff" --body "$D/body" --files "$D/files" 2>&1; }
t "added .m warns" grep -q "warning: new file at the repo root: .m (stray" <<<"$(g .m)"
t "added tools/x does not" bash -c '! grep -q "repo root" <<<"$1"' _ "$(g tools/x)"
t "edited root file does not" bash -c '! grep -q "repo root" <<<"$1"' _ "$(g README.md edit)"
exit $fail
