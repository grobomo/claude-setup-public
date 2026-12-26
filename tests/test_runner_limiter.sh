#!/bin/bash
# Tests for modules/runner/limiter.py (#1786): unit table, the dispatch
# scenarios still pass through the limiter, and mutations that must be CAUGHT:
# a fail-closed row made fail-open, a fail-open row made fail-closed, replies
# not first, the once-per-reset notice repeated.
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/runner/test_limiter.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
out=$(tests/harness/run-scenario runner-three-runs); rc=$?
echo "runner-three-runs through the limiter: rc=$rc"
[ $rc = 77 ] || [ $rc = 0 ] || { echo "$out" | tail -n 5; fails=$((fails + 1)); }
m() { # label file old new
  local label=$1; shift
  out=$(tools/run-mutation "$@" -- python3 -I tests/runner/test_limiter.py 2>&1 | head -n 1)
  echo "mutation $label: $out"
  case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
}
L=modules/runner/limiter.py
m "fail-closed slots row becomes fail-open" $L 'return "refuse", "slots.json missing or unreadable", pains' 'return "admit", "", pains'
m "fail-open RAM row becomes fail-closed" $L 'if mem is None:
        pains.append(("limiter.ram_unreadable", "limiter could not read MemAvailable; admitted"))' 'if mem is None:
        return "refuse", "ram", pains'
m "replies not first" $L '0 if p.get("kind") == "reply" or p.get("role") == "secretary" else 1' '1'
m "notice repeated every time" $L '(None if key == last_notice else text)' 'text'
m "refusal with quota left raises no pain" $L 'if not usage_wait:  # quota' 'if False:  # quota'
[ $fails = 0 ] && echo "ok: runner limiter tests" || echo "FAIL: $fails"
exit $((fails > 0))
