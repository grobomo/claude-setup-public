#!/bin/bash
# Tests for #1792 (plan rebuild-phase-1 step 7): the RCA scenarios pass on the
# real hub and fail on their old-model stand-ins; lease-expires passes on stub
# and hub; the steps verbs kill and jump work; the draft unit verifies.
set -u
cd "$(dirname "$0")/.." || exit 1
export HARNESS_NO_SLOT=1
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
T=$(mktemp -d); out=$T/out
run() { tests/harness/run-scenario --target "$1" "$2" >"$out" 2>&1; echo $?; }
trap 'rm -rf "$T"' EXIT
want() {  # want TARGET SCENARIO RC
    local rc; rc=$(run "$1" "$2")
    if [ "$rc" = "$3" ]; then ok "$2 on $1 -> $rc"; else bad "$2 on $1 -> $rc, wanted $3"; head -3 "$out"; fi
}
[ -f modules/hub/hub.py ] || { echo "skip test_harness_rca_1792: no modules/hub/hub.py"; exit 0; }
want stub lease-expires 0
want hub lease-expires 0
for s in rca-0014-many-writers rca-0009-handoff-lost; do
    want hub "$s" 0
    want old-model "$s" 1
done
# the stub keeps state in memory: a kill loses the handoff, which proves kill restarts
want stub rca-0009-handoff-lost 1
# each RCA scenario names its record, and the record exists
for d in tests/harness/scenarios/rca-*/; do
    n=$(basename "$d" | cut -d- -f2)
    if ls wiki/rca/"$n"-*.md >/dev/null 2>&1 && grep -q "wiki/rca/$n-" "$d/steps"; then ok "$(basename "$d") cites wiki/rca/$n"; else bad "$(basename "$d"): no wiki/rca/$n record cited"; fi
done
if command -v systemd-analyze >/dev/null; then
    cp modules/hub/claude-hub.service "$T/claude-hub.service"
    # verify also loads host units; their warnings are not ours (#1792 fix)
    rc=0; v=$(systemd-analyze verify "$T/claude-hub.service" 2>&1) || rc=$?
    mine=$(printf '%s\n' "$v" | grep 'claude-hub' || true)
    if [ "$rc" = 0 ] && [ -z "$mine" ]; then ok "claude-hub.service verifies"; else bad "claude-hub.service (rc $rc): ${mine:-$v}"; fi
else
    echo "skip claude-hub.service: no systemd-analyze"
fi
if [ "$fails" = 0 ]; then echo "PASS test_harness_rca_1792"; else echo "FAILED $fails"; exit 1; fi
