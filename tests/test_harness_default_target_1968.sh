#!/bin/bash
# Tests for #1968: a scenario's setup.json "target" is the
# default; --target and HUB_TARGET still win.
set -u
cd "$(dirname "$0")/.." || exit 1
export HARNESS_NO_SLOT=1
unset HUB_TARGET
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
[ -f modules/hub/hub.py ] || { echo "skip: no hub.py"; exit 0; }
s=rca-0009-handoff-lost
r=tests/harness/run-scenario
grep -q '"target": "hub"' "tests/harness/scenarios/$s/setup.json" \
    && ok "$s names target hub" || bad "$s: no target key"
$r "$s" >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && ok "default -> hub, pass" || bad "default rc $rc"
$r --target stub "$s" >/dev/null 2>&1; rc=$?
[ "$rc" = 1 ] && ok "--target stub wins" || bad "--target stub rc $rc"
HUB_TARGET=stub $r "$s" >/dev/null 2>&1; rc=$?
[ "$rc" = 1 ] && ok "HUB_TARGET wins" || bad "HUB_TARGET rc $rc"
out=$(tests/harness/run-all-scenarios --only "$s" 2>/dev/null)
case $out in *"PASS $s"*) ok "run-all: PASS $s" ;;
    *) bad "run-all: $out" ;; esac
if [ "$fails" = 0 ]; then echo "PASS test_harness_default_target_1968"
else echo "FAILED $fails"; exit 1; fi
