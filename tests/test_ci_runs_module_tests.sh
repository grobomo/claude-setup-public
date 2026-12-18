#!/usr/bin/env bash
# Every modules/*/tests/*.sh must be named in a workflow under
# .github/workflows/ or listed (with a reason) as one file in
# tests/ci-not-run.d/ (#889, #1162). The file is named after the test path
# with "/" -> "__" plus ".txt"; its content is the reason (one line).
# Python tests (modules/*/tests/test_*.py) are checked too. A test counts as run
# when a workflow names it OR a tools/local-tests.d/*.conf command names it
# (local-tests.yml runs those on PRs) (#1311).
# Also flags stale or double entries.
# Usage: bash tests/test_ci_runs_module_tests.sh
# Env (for tests): ROOT, WF_DIR, LIST_DIR, LOCAL_DIR override the defaults.
set -u
ROOT=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
WF_DIR=${WF_DIR:-$ROOT/.github/workflows}
LIST_DIR=${LIST_DIR:-$ROOT/tests/ci-not-run.d}
LOCAL_DIR=${LOCAL_DIR:-$ROOT/tools/local-tests.d}
rc=0
entry() { printf '%s/%s.txt' "$LIST_DIR" "${1//\//__}"; }
in_list() { [ -f "$(entry "$1")" ]; }
in_wf() {
  cat "$WF_DIR"/*.yml | grep -qF "$1" && return 0
  # local-tests.d line: PREFIX<TAB>COMMAND; only the command column counts
  cat "$LOCAL_DIR"/*.conf 2>/dev/null | awk -F'\t' '{print $2}' | grep -qF "$1"
}
cd "$ROOT" || exit 2
n=0
for f in modules/*/tests/*.sh modules/*/tests/test_*.py; do
  [ -e "$f" ] || continue
  n=$((n+1))
  if in_wf "$f"; then
    in_list "$f" && { echo "FAIL  $f is run by CI or local-tests.d and also in ci-not-run.d"; rc=1; }
  elif in_list "$f"; then
    reason=$(tr -d '[:space:]' < "$(entry "$f")")
    [ -n "$reason" ] || { echo "FAIL  $f: no reason in ci-not-run.d"; rc=1; }
  else
    echo "FAIL  $f: not run by any workflow or local-tests.d and not in tests/ci-not-run.d/"; rc=1
  fi
done
for e in "$LIST_DIR"/*.txt; do
  [ -e "$e" ] || continue
  b=$(basename "$e" .txt)
  [ -f "${b//__//}" ] || { echo "FAIL  ci-not-run.d names missing file ${b//__//}"; rc=1; }
done
[ "$rc" = 0 ] && echo "PASS  all $n module tests are run in CI or listed with a reason"
exit "$rc"
