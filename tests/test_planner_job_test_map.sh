#!/bin/bash
# The planner-run clock job must map to both planner runner tests (#3551).
cd "$(dirname "$0")/.." || exit 1
out=$(tools/run-local-tests --list modules/clock/user-jobs-fast.d/planner-run)
for t in tests/runner/test_planner_run.py tests/runner/test_planner_cards_retry.py; do
  grep -q "$t" <<<"$out" || { echo "FAIL: --list lacks $t"; exit 1; }
done
echo "ok: planner-run maps both tests"
