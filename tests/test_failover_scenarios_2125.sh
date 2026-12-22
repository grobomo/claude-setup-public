#!/bin/bash
# The 7 failover scenarios of part A (#2125) pass, and each fails under its mutation.
cd "$(dirname "$0")/.." || exit 1
rc=0
for n in stale-client old-returns partition self-fence no-fence-confirm epoch-lost late-backup; do
    out=$(bash tests/harness/run-scenario "failover-$n" 2>&1) || { echo "FAIL failover-$n: $out"; rc=1; continue; }
    echo "$out" | grep -E '^ok '
done
O=$(mktemp) || exit 1
trap 'rm -f "$O"' EXIT
S='modules/hub/store.py'
H='modules/hub/hub.py'  # #2152: a fenced write must be 409 stale_epoch, not 500
F='modules/failover/fence-self'
R='modules/restore/receive-backup'
P='modules/failover/promote'
E='modules/failover/epoch-authority'
# scenario|file|old|new: one mutation per scenario
while IFS='|' read -r n f old new; do
    if tools/run-mutation "$f" "$old" "$new" -- bash tests/harness/run-scenario "failover-$n" >"$O" 2>&1; then
        echo "caught failover-$n: $(grep -m1 'FAIL:' "$O")"
    else
        echo "NOT CAUGHT failover-$n"; cat "$O"; rc=1
    fi
done <<MUT
stale-client|$S|if role != "primary" and not fence_route:|if False:
stale-client|$H|return self.c["error_codes"]["stale_epoch"], body|return 500, body
old-returns|$F|c.execute("UPDATE fence SET role='fenced'")|c.execute("SELECT 1")
partition|$F|c.execute("UPDATE fence SET role='fenced'")|c.execute("SELECT 1")
self-fence|$S|if role != "primary" and not fence_route:|if False:
no-fence-confirm|$P|if not a["old_off"]:|if False:
epoch-lost|$E|die(E_LOST, "epoch file empty or damaged; restore it by hand")|return 0
late-backup|$R|if ep < held:|if False:
MUT
exit $rc
