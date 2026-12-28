#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# #3632: the P0 step how-to names the env vars, decision 0249, and
# each env var exists in the code.
D=$(cd "$(dirname "$0")/.." && pwd)
P=$D/wiki/howto/p0-step-route.md
fail=0
ck() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
ck "page exists" '[ -f "$P" ]'
ck "index line" 'grep -q "^<!-- Index: P0 step route: how step keys reach standby workers" "$P"'
ck "names decision 0249" 'grep -q "0249" "$P"'
for v in P0_STEP_FEED P0_STEP_CLAIMS P0_STEP_TICKS P0_STEP_LEASE_S; do
  ck "page names $v" 'grep -q "$v" "$P"'
  ck "code has $v" 'grep -q "$v" "$D/modules/runner/p0_step.py" "$D/tools/route-start"'
done
ck "undo line" 'grep -q "^Undo: delete the page" "$P"'
long=$(awk '/^```/{f=!f;next} f&&length>38' "$P")
ck "code blocks 38 cols" '[ -z "$long" ]'
exit $fail
