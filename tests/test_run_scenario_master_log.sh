#!/bin/bash
# Test for #3701: run-scenario's host path sends master-log lines to
# its own temp dir, never to HOME/XDG_STATE_HOME (the live log).
set -u
cd "$(dirname "$0")/.." || exit 1
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
L=$(mktemp -d); trap 'rm -rf "$L"' EXIT
live=claude-setup/master-log/master.jsonl
out=$(env -u MASTER_LOG_DIR HARNESS_NO_SLOT=1 HOME="$L/home" \
    XDG_STATE_HOME="$L/state" \
    tests/harness/run-scenario master-log-probe 2>&1); rc=$?
if [ "$rc" = 0 ]; then ok "probe scenario passes"; else bad "probe rc=$rc: $out"; fi
n=$(find "$L" -path "*$live" | wc -l)
if [ "$n" = 0 ]; then ok "no live master.jsonl under L"; else bad "live log written under L"; fi
RS=tests/harness/run-scenario
# shellcheck disable=SC2016  # literal $T wanted
if grep -q 'MASTER_LOG_DIR=\$T/master-log MASTER_LOG_JOURNAL=0' $RS; then ok "host export"; else bad "host export missing"; fi
if grep -q '^#.*MASTER_LOG_DIR.*MASTER_LOG_JOURNAL=0' $RS; then ok "header names both"; else bad "header Env lines"; fi
[ "$fails" = 0 ] || exit 1
