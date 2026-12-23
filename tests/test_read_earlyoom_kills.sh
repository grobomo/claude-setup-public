#!/usr/bin/env bash
# Tests #1614: tools/read-earlyoom-kills with a fake journalctl.
# shellcheck disable=SC2034
# Usage: bash tests/test_read_earlyoom_kills.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
R=$ROOT/tools/read-earlyoom-kills
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
fake() { printf '#!/bin/sh\necho "$@" > %s/args\n%s\n' "$T" "$1" > "$T/jc"; chmod +x "$T/jc"; }
export JOURNALCTL_CMD=$T/jc
fake 'cat <<X
2026-12-19T19:22:01+0800 h earlyoom[1]: mem avail:  150 of 2400 MiB ( 6.2 %), swap free:  20 of  512 MiB ( 4.0 %)
2026-12-19T19:22:01+0800 h earlyoom[1]: low memory! at or below SIGTERM limits: mem 8.00 %, swap 30.00 %
2026-12-19T19:22:01+0800 h earlyoom[1]: sending SIGTERM to process 4242 uid 1001 "claude": badness 800, VmRSS 300 MB
2026-12-19T19:22:02+0800 h earlyoom[1]: process 4242 exited after 0.1 seconds
X'
out=$(sh "$R" 6); rc=$?
check "kill lines shown, noise (mem avail) dropped" '[ $rc = 0 ] && [[ "$out" == *"sending SIGTERM to process 4242"* ]] && [[ "$out" != *"mem avail:"* ]] && [ "$(echo "$out" | wc -l)" = 3 ]'
check "asks the system journal, unit earlyoom, N hours" 'grep -q -- "--system -u earlyoom --since -6h" "$T/args"'
fake 'echo "Hint: You are currently not seeing messages from other users and the system."; exit 1'
out=$(sh "$R"); rc=$?
check "no journal rights: clear line, exit 2" '[ $rc = 2 ] && [[ "$out" == *"needs group systemd-journal"* ]]'
fake 'echo "-- No entries --"'
out=$(sh "$R"); rc=$?
check "no kills: says so, exit 0" '[ $rc = 0 ] && [[ "$out" == "no earlyoom kills in the last 24h" ]]'
out=$(sh "$R" "1;rm" 2>&1); rc=$?
check "bad hours refused" '[ $rc = 64 ]' # rc read by eval
# #2499: listed in /etc/group, process lacks it -> one sg re-run
B=$T/bin; mkdir "$B"; export SGLOG=$T/sglog; : > "$SGLOG"
printf '#!/bin/sh\necho "systemd-journal:x:190:me,bob"\n' > "$B/getent"
printf '#!/bin/sh\n[ "$1" = -un ] && echo me || echo "me wheel"\n' > "$B/id"
printf '#!/bin/sh\necho sg >> "$SGLOG"\necho "SG-OUT"\n' > "$B/sg"
chmod +x "$B"/*
fake 'echo "Hint: You are currently not seeing messages from other users and the system."; exit 1'
out=$(PATH=$B:$PATH sh "$R"); rc=$?
check "listed but lacking: one sg run, output passes" '[ $rc = 0 ] && [ "$out" = SG-OUT ] && [ "$(wc -l < "$SGLOG")" = 1 ]'
: > "$SGLOG"
out=$(READ_EARLYOOM_SG=1 PATH=$B:$PATH sh "$R"); rc=$?
check "guard set: no second sg, old hint" '[ $rc = 2 ] && [ ! -s "$SGLOG" ] && [[ "$out" == *"needs group systemd-journal"* ]]'
printf '#!/bin/sh\necho "systemd-journal:x:190:bob"\n' > "$B/getent"
out=$(PATH=$B:$PATH sh "$R"); rc=$?
check "not listed: old hint, no sg" '[ $rc = 2 ] && [ ! -s "$SGLOG" ] && [[ "$out" == *"needs group"* ]]'
printf '#!/bin/sh\necho "systemd-journal:x:190:me"\n' > "$B/getent"
printf '#!/bin/sh\nexit 1\n' > "$B/sg"
out=$(PATH=$B:$PATH sh "$R"); rc=$?
check "sg fails: hint plus log out and in" '[ $rc = 2 ] && [[ "$out" == *"log out and in"* ]]'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
