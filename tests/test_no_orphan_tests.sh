#!/bin/bash
# #473: every tests/test_*.sh and test_*.py must run somewhere: named in
# a tools/local-tests.d/*.conf, the CI workflow, or
# tools/ci-only-tests.txt. Else nobody runs it.
# Subfolder tests (tests/sub/test_*) count too (#3235); one no list
# names still counts as run when a top-level tests/test_*.sh or .py
# holds its folder path and its file stem as whole words (grep -w).
# Untracked new tests count too (#762): the local run is before commit.
# Env: D=repo root (default: this repo), for the tests below.
D=${D:-$(cd "$(dirname "$0")/.." && pwd)}
cd "$D" || exit 2
lists="$(ls tools/local-tests.d/*.conf 2>/dev/null) .github/workflows/test-modules.yml tools/ci-only-tests.txt"
n=0; bad=0
tp='(^|/)tests/(.*/)?test_[^/]*\.(sh|py)$'
for f in $lists; do
  [ -f "$f" ] || { echo "FAIL missing list $f"; bad=1; }
done
while IFS= read -r t; do
  n=$((n+1))
  # shellcheck disable=SC2086
  grep -qF "$t" $lists 2>/dev/null && continue
  case $t in
    tests/*/*)
      dir=${t%/*}/; stem=${t##*/}; stem=${stem%.*}
      for r in tests/test_*.sh tests/test_*.py; do
        [ -f "$r" ] && grep -qF "$dir" "$r" && grep -qw "$stem" "$r" && continue 2
      done ;;
  esac
  echo "FAIL orphan test: $t"; bad=1
done < <(git ls-files -co --exclude-standard | grep -E "$tp")
# #2214: only tests/test_queue_N_steps.sh may read wiki/queue/NNNN.steps.
# retire_steps removes that one test with the file; any other reader
# would fail the retire PR. The pattern is built so this file is clean.
pat='wiki/queue/[0-9]{4}[.]'"steps"
while IFS= read -r t; do
  case $t in */test_queue_[0-9]*_steps.sh) continue ;; esac
  if grep -qE "$pat" "$t"; then
    echo "FAIL steps reader: $t (move the check into tests/test_queue_N_steps.sh)"; bad=1
  fi
done < <(git ls-files -co --exclude-standard | grep -E "$tp")
[ "$n" -gt 0 ] || { echo "FAIL no test files found"; bad=1; }
[ $bad -eq 0 ] && echo "ok: $n test files, none orphaned"
exit $bad
