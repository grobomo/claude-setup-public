#!/usr/bin/env bash
# run-local-tests prints a suite count + ETA line and logs timings (#1504).
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export RUN_LOCAL_TESTS_HELD=
# shellcheck disable=SC2034  # r1, r2 are read inside eval
fail=0
t() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }
export RUN_LOCAL_TESTS_TIMING_LOG="$T/log" RUN_LOCAL_TESTS_SHELLCHECK=0
r1=$(tools/run-local-tests tests/test_ci_not_run_dir.sh 2>&1)
t "count line printed" 'echo "$r1" | grep -qE "^run-local-tests: [0-9]+ suites, ETA "'
t "first run: unknown ETA" 'echo "$r1" | grep -q "ETA unknown"'
t "timing log written" 'grep -qE "^[0-9.]+ " "$T/log"'
r2=$(tools/run-local-tests tests/test_ci_not_run_dir.sh 2>&1)
t "second run: numeric ETA" 'echo "$r2" | grep -qE "ETA ~[0-9]+s"'
exit $fail
