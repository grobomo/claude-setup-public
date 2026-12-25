#!/bin/bash
# Tests for the master-log lines of deadman-check (#2933).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir -p "$T/d/group"
printf 'me ssh-me 5\npeer ssh-peer 5\n' > "$T/peers"
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"
export MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
L=$T/ml/master.jsonl
run() { unset MASTER_LOG_CMD; [ -n "${2:-}" ] && export MASTER_LOG_CMD=$2
  DEADMAN_DIR=$T/d GROUP_PEERS=$T/peers GROUP_SELF=me GROUP_BEAT=/nonexistent \
    DEADMAN_CHANNELS=file:$T/out python3 -I "$D/deadman-check" --at "$1" 2>/dev/null; }
beat() { printf '{"at": %s, "from_at": %s}' "$1" "$1" > "$T/d/group/peer.json"; }
beat 1000; run 1060; rc=$?
chk "fresh: exit 0, no line" '[ $rc = 0 ] && [ ! -s "$L" ]'
run 5000; rc=$?
chk "stale: one peer_silent line, level 2" '[ "$(wc -l < "$L")" = 1 ] && grep -q alarm.peer_silent "$L" && grep -q alarms "$L" && grep -Eq "\"(level|lvl)\": ?2" "$L"'
run 5060
chk "still late: no second line" '[ "$(wc -l < "$L")" = 1 ]'
beat 5100; run 5120
chk "back: one cleared line" '[ "$(wc -l < "$L")" = 2 ] && tail -n 1 "$L" | grep -q alarm.cleared'
beat 1000; run 9000 "$T/bad"; rc=$?
chk "failing writer: exit unchanged (0)" '[ $rc = 0 ]'
run 9100 "$T/missing"; rc=$?
chk "missing writer: exit unchanged (0)" '[ $rc = 0 ]'
exit $fail
