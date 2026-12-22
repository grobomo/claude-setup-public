#!/usr/bin/env bash
# #2097: brief says live checks < 60 s; lint warns (exit 0)
# on the full router test file.
cd "$(dirname "$0")/.." || exit 1
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; fail=$((fail+1)); }
if grep -qF 'must finish in under 60 s on a busy host' tools/route-start
then ok "brief has the 60 s rule"; else no "brief lacks 60 s rule"; fi
B='## Live check:\n- bash tests/test_route_cards_to_workers.sh\n'
OUT=$(printf '%b' "$B" | tools/run-live-checks --lint); RC=$?
if [ $RC = 0 ]; then ok "slow test: warn, not refuse"; else no "slow test refused (rc $RC)"; fi
if echo "$OUT" | grep -q '^WARN .*always times out'
then ok "slow test: warning printed"; else no "no warning: $OUT"; fi
B='## Live check:\n- grep -q x tools/route-start\n'
OUT=$(printf '%b' "$B" | tools/run-live-checks --lint)
if echo "$OUT" | grep -q WARN; then no "grep line warned"; else ok "grep line: no warning"; fi
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
