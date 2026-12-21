#!/bin/bash
# Tests for modules/runner/dispatch.py (#1780): unit tests, the four runner
# scenarios (three runs, kill -9 of the scope, kill of claude only, hub
# down), the draft units, and mutations that must be CAUGHT: the attempt
# limit and the lease-expiry (failed run) counting.
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/runner/test_dispatch.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
for s in three-runs kill-9 kill-claude hub-down; do
  out=$(tests/harness/run-scenario runner-$s); rc=$?
  echo "runner-$s: rc=$rc"
  [ $rc = 77 ] || [ $rc = 0 ] || { echo "$out" | tail -n 5; fails=$((fails + 1)); }
done
if command -v systemd-analyze >/dev/null; then
  D=$(mktemp -d); U=$(mktemp -d)
  trap 'rm -rf "$D" "$U"' EXIT
  cp modules/runner/runner.service.draft "$U/runner.service"
  cp modules/runner/runner.timer.draft "$U/runner.timer"
  XDG_RUNTIME_DIR=$D systemd-analyze --user verify "$U/runner.service" "$U/runner.timer"
  rc=$?
  echo "systemd-analyze verify: rc=$rc"
  [ $rc = 0 ] || fails=$((fails + 1))
fi
m() { # label file old new -- test cmd...
  local label=$1; shift
  out=$(tools/run-mutation "$@" 2>&1 | head -n 1)
  echo "mutation $label: $out"
  case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
}
R=modules/runner/dispatch.py
m "limit 99 (scenario)" $R 'MAX_ATTEMPTS = 3 ' 'MAX_ATTEMPTS = 99 ' -- tests/harness/run-scenario runner-kill-9
m "limit 99 (unit)" $R 'MAX_ATTEMPTS = 3 ' 'MAX_ATTEMPTS = 99 ' -- python3 -I tests/runner/test_dispatch.py
O='if open_run:  # newest'
m "expiry not counted (scenario)" $R "$O" 'if False:  # newest' -- tests/harness/run-scenario runner-kill-9
m "expiry not counted (unit)" $R "$O" 'if False:  # newest' -- python3 -I tests/runner/test_dispatch.py
[ $fails = 0 ] && echo "ok: runner dispatch tests" || echo "FAIL: $fails"
exit $((fails > 0))
