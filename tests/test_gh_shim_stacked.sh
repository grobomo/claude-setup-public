#!/usr/bin/env bash
# Tests #1613 (RCA 0031): two shim copies on PATH reach the real gh
# fast, with one logged call. Usage: bash tests/test_gh_shim_stacked.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state
unset GH GH_REAL GH_SHIM_SKIP GH_SHIM_ACTIVE
mkdir -p "$T/a/gh-shim" "$T/b/gh-shim" "$T/real"
for d in a b; do  # shim finds gh_limit.py one dir up
  cp "$ROOT/tools/gh-shim/gh" "$T/$d/gh-shim/gh"
  cp "$ROOT/tools/gh_limit.py" "$ROOT/tools/atomic_write.py" "$T/$d/"
done
printf '#!/bin/sh\necho "ARGS:$*"\n' > "$T/real/gh"
chmod +x "$T/real/gh"
P=$T/a/gh-shim:$T/b/gh-shim:$T/real:/usr/bin:/bin
fail=0
out=$(PATH=$P timeout 5 gh issue view 5); rc=$?
if [ "$out" = "ARGS:issue view 5" ] && [ $rc = 0 ]; then
  echo "PASS  T1 real gh reached within 5 s"
else echo "FAIL  T1 rc=$rc out=$out"; fail=1; fi
n=$(wc -l < "$T/state/calls.tsv")
if [ "$n" = 1 ]; then echo "PASS  T2 one call logged"
else echo "FAIL  T2 logged $n"; fail=1; fi
out=$(GH_SHIM_ACTIVE=1 PATH=$P timeout 5 gh x); n2=$(wc -l < "$T/state/calls.tsv")
if [ "$out" = "ARGS:x" ] && [ "$n2" = 1 ]; then echo "PASS  T3 marker set: no extra log"
else echo "FAIL  T3 out=$out n=$n2"; fail=1; fi
exit $fail
