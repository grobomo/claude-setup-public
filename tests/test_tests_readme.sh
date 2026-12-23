#!/bin/bash
# #2385: tests/README.md names tools/run-local-tests, and every
# group it lists (`test_X_*` or `dir/`) still matches a file.
D=$(cd "$(dirname "$0")/.." && pwd)
R=${README:-$D/tests/README.md}
T=${TESTS_DIR:-$D/tests}
fail=0 n=0
grep -qF 'tools/run-local-tests' "$R" ||
  { echo "FAIL: README lacks tools/run-local-tests"; fail=1; }
while IFS= read -r g; do
  n=$((n+1))
  case $g in
    */) [ -d "$T/${g%/}" ] || { echo "FAIL: no dir $g"; fail=1; } ;;
    *) # shellcheck disable=SC2086
       ls $T/$g >/dev/null 2>&1 || { echo "FAIL: no file $g"; fail=1; } ;;
  esac
done < <(grep -oE '`(test_[a-z0-9]+_\*|[a-z0-9-]+/)`' "$R" | tr -d '`' | sort -u)
[ $n -gt 0 ] || { echo "FAIL: no groups listed"; exit 1; }
[ $fail = 0 ] && echo "ok: README names run-local-tests, $n groups match"
exit $fail
