#!/usr/bin/env bash
# Cases for tests/test_ci_runs_module_tests.sh on a throwaway tree (#1162).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
mk() { # fresh tree with one module test, workflow empty, list dir empty
  rm -rf "$T/r"; mkdir -p "$T/r/modules/m/tests" "$T/r/wf" "$T/r/d"
  : > "$T/r/modules/m/tests/t.sh"; echo "name: x" > "$T/r/wf/a.yml"
}
run() { ROOT="$T/r" WF_DIR="$T/r/wf" LIST_DIR="$T/r/d" bash "$HERE/test_ci_runs_module_tests.sh" 2>&1; }
expect() { # name want_rc want_text
  out=$(run); rc=$?
  if [ "$rc" = "$2" ] && grep -q "$3" <<<"$out"; then echo "ok    $1"
  else echo "FAIL  $1 (rc=$rc): $out"; fails=1; fi
}
mk; echo "needs podman" > "$T/r/d/modules__m__tests__t.sh.txt"
expect "listed with reason passes" 0 "^PASS"
mk; expect "not run, not listed fails" 1 "not run by any workflow"
mk; : > "$T/r/d/modules__m__tests__t.sh.txt"
expect "empty reason fails" 1 "no reason"
mk; printf ' \n' > "$T/r/d/modules__m__tests__t.sh.txt"
expect "blank reason fails" 1 "no reason"
mk; echo "r" > "$T/r/d/modules__m__tests__t.sh.txt"; echo "modules/m/tests/t.sh" > "$T/r/wf/a.yml"
expect "run by CI and listed fails" 1 "also in ci-not-run.d"
mk; echo "modules/m/tests/t.sh" > "$T/r/wf/a.yml"; echo "r" > "$T/r/d/modules__m__tests__gone.sh.txt"
expect "entry for missing test fails" 1 "missing file modules/m/tests/gone.sh"
exit "$fails"
