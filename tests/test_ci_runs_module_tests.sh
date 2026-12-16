#!/usr/bin/env bash
# Every modules/*/tests/*.sh must be named in a workflow under
# .github/workflows/ or listed (with a reason) in tests/ci-not-run.txt
# (#889). Also flags stale or double entries in that list.
# Usage: bash tests/test_ci_runs_module_tests.sh
# Env (for tests): ROOT, WF_DIR, LIST override the defaults.
set -u
ROOT=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
WF_DIR=${WF_DIR:-$ROOT/.github/workflows}
LIST=${LIST:-$ROOT/tests/ci-not-run.txt}
rc=0
in_list() { grep -v '^#' "$LIST" | awk -v f="$1" '$1==f{r=1} END{exit !r}'; }
in_wf() { cat "$WF_DIR"/*.yml | grep -qF "$1"; }
cd "$ROOT" || exit 2
n=0
for f in modules/*/tests/*.sh; do
  n=$((n+1))
  if in_wf "$f"; then
    in_list "$f" && { echo "FAIL  $f is run by CI and also in ci-not-run.txt"; rc=1; }
  elif in_list "$f"; then
    reason=$(grep -v '^#' "$LIST" | awk -v f="$f" '$1==f{$1="";print}')
    [ -n "${reason# }" ] || { echo "FAIL  $f: no reason in ci-not-run.txt"; rc=1; }
  else
    echo "FAIL  $f: not run by any workflow and not in tests/ci-not-run.txt"; rc=1
  fi
done
while read -r f; do
  [ -f "$f" ] || { echo "FAIL  ci-not-run.txt names missing file $f"; rc=1; }
done < <(grep -v "^#" "$LIST" | awk 'NF{print $1}')
[ "$rc" = 0 ] && echo "PASS  all $n module tests are run in CI or listed with a reason"
exit "$rc"
