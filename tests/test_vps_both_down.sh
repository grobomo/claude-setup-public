#!/bin/bash
# Tests for the vps-both-down scenario and fake-hosted-check (#1843, plan rebuild-phase-7 X4):
# the scenario must pass, and each mutation (the fake check never alerts, the ping is
# skipped, the grace is wrong, the fake alerts only one channel) must make it fail.
cd "$(dirname "$0")/.." || exit 1
fails=0
out=$(tests/harness/run-scenario vps-both-down); rc=$?
echo "vps-both-down: rc=$rc $out"
[ $rc = 77 ] || [ $rc = 0 ] || fails=$((fails + 1))
mut() {   # mut NAME FILE OLD NEW: the mutated copy must fail the scenario
    local name=$1; shift
    out=$(tools/run-mutation "$@" -- tests/harness/run-scenario vps-both-down 2>&1 | head -n 1)
    echo "mutation $name: $out"
    case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
}
mut "fake check never alerts" tests/harness/fake-hosted-check 'S["alerting"] = True
        S["alerts"] += 1' 'S["alerting"] = False'
mut "ping is skipped" modules/deadman/third-watcher-ping '[ -r "$f" ] || exit 0' 'exit 0'
mut "fake check ignores the grace" tests/harness/fake-hosted-check '> A.grace_min * 60' '> 10 * 60'
mut "alert on one channel only" tests/harness/fake-hosted-check 'for c in CH:' 'for c in CH[:1]:'
[ $fails = 0 ] && echo "ok: vps-both-down tests" || echo "FAIL: $fails"
exit $((fails > 0))
