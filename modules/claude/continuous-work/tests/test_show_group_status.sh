#!/usr/bin/env bash
# #2820: show-session-facts.sh prints one "Group watch:" line from the
# status command (GROUP_STATUS_CMD, fake here). Usage: bash tests/test_show_group_status.sh [FACTS_SCRIPT]
export SESSION_HEADLESS=0
# shellcheck disable=SC2016
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
F=${1:-$HERE/show-session-facts.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export HOME=$T STATE_DIR=$T/state PROJECT_DIR=$T/p BOARD_CMD='' SECRETARY_CMD='' \
  SYSTEMCTL_CMD=true SNAPSHOT_LOG=$T/snap.log PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD=''
mkdir -p "$STATE_DIR" "$PROJECT_DIR"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:-}"; fail=$((fail+1)); fi; }
run() { out=$(GROUP_STATUS_CMD="$1" sh "$F" </dev/null 2>&1 | grep 'Group watch' || true); }
mk() { printf '#!/bin/sh\n%s\n' "$2" > "$T/$1"; chmod +x "$T/$1"; }

mk ok 'printf "main 3 ok\nvps1 5 ok\n"'
run "$T/ok"
check "1 all ok: one line" '[ "$out" = "- Group watch: main ok, vps1 ok" ]'

mk late 'printf "main 3 ok\nvps1 42 late\nvps2 - never\n"'
run "$T/late"
check "2 late peer named with minutes" '[ "$out" = "- Group watch: main ok, vps1 late 42m, vps2 never beat" ]'

mk empty ':'
run "$T/empty"
check "3 empty output: no line" '[ -z "$out" ]'
mk fail 'echo "vps1 5 ok"; exit 1'
run "$T/fail"
check "4 failing command: no line" '[ -z "$out" ]'
mk slow 'sleep 6; echo "vps1 5 ok"'
run "$T/slow"
check "5 slow command (over 3 s): no line" '[ -z "$out" ]'
run ""
check "6 command off: no line" '[ -z "$out" ]'

mk many 'for i in 1 2 3 4 5 6 7 8; do echo "p$i 1 ok"; done'
run "$T/many"
check "7 8 peers: 6 shown and +2 more" '[ "$out" = "- Group watch: p1 ok, p2 ok, p3 ok, p4 ok, p5 ok, p6 ok, +2 more" ]'

echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
