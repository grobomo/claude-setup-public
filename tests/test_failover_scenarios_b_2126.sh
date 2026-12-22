#!/bin/bash
# Tests for the failover-* harness scenarios, part B (#2126): each of the 6 must pass,
# and one mutation of the real code must make it fail (tools/run-mutation, temp copy).
cd "$(dirname "$0")/.." || exit 1
fails=0
mut() {   # mut SCENARIO FILE OLD NEW: the mutated copy must fail SCENARIO
    local scn=$1; shift
    out=$(tools/run-mutation "$@" -- tests/harness/run-scenario "$scn" 2>&1 | grep -E "^(CAUGHT|NOT CAUGHT|FAIL)" | head -n 2 | tr '\n' ' ')
    echo "mutation $scn: $out"
    case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
}
for n in double-promote promote-kill vps-dies rollback clock-jump full-cycle; do
    out=$(tests/harness/run-scenario failover-$n 2>&1 | grep -E "^(ok|FAIL):"); rc=$?
    echo "failover-$n: $out"
    case $out in "ok: "*) ;; *) fails=$((fails + 1)) ;; esac
done
mut failover-double-promote modules/failover/epoch-authority 'fcntl.flock(fd, fcntl.LOCK_EX)' 'pass'
mut failover-promote-kill modules/failover/promote 'if resumed and g[0] == 0' 'if False and g[0] == 0'
mut failover-vps-dies modules/hub/store.py 'json.dumps(data or {}), epoch))' 'json.dumps(data or {}), 0))'
mut failover-rollback modules/failover/promote '{"to_role": "fenced"}' '{"to_role": "primary"}'
mut failover-clock-jump modules/hub/store.py 'VALUES (?,?,?,?,?)",
                                (etype, self.clock.now(), agent' 'VALUES (?,?,?,?,?)",
                                (etype, 1, agent'
mut failover-full-cycle modules/restore/takeback 'if not env("TAKEBACK_EPOCH_CMD", ""):' 'if True:'
[ $fails = 0 ] && echo "ok: failover scenarios part B tests" || echo "FAIL: $fails"
exit $((fails > 0))
