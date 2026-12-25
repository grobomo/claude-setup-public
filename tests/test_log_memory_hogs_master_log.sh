#!/usr/bin/env bash
# #2909: tools/log-memory-hogs adds resource.swap / resource.ram master-log lines.
# LMH=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
L=${LMH:-$ROOT/tools/log-memory-hogs}
export PROC=$T/proc MEMINFO=$T/meminfo SLICES=$T/slices OUT=$T/out/h.jsonl
export MASTER_LOG_CMD=$ROOT/tools/master-log MASTER_LOG_DIR=$T/ml
J=$MASTER_LOG_DIR/master.jsonl
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      log: $(cat "$J" 2>/dev/null)"; fail=$((fail+1)); fi; }
mem() { printf 'SwapTotal: 524288 kB\nSwapFree: %s kB\nMemAvailable: %s kB\n' "$1" "$2" > "$MEMINFO"; }
mkdir -p "$PROC/1"
printf 'Name:\thogger\nUid:\t0\t0\t0\t0\nVmRSS:\t102400 kB\nVmSwap:\t0 kB\n' > "$PROC/1/status"
run() { NOW=$1 python3 -I "$L" "${@:2}"; }
n() { grep -c "$1" "$J" 2>/dev/null || true; }
fresh() { rm -rf "$MASTER_LOG_DIR" "$T/out"; }

mem 400000 900000; run 1000
check "M1 memory fine: no master-log line" '[ ! -s "$J" ]'
fresh; mem 100000 900000; run 1000
check "M2 low swap: one resource.swap, level 1, subject = top comm" \
  '[ "$(n resource.swap)" = 1 ] && grep resource.swap "$J" | grep -q hogger && grep resource.swap "$J" | grep -q "\"level\": *1" && grep resource.swap "$J" | grep -q "\"part\": *\"resources\""'
check "M3 low swap only: no ram line; msg has MB" '[ "$(n resource.ram)" = 0 ] && grep -q "avail 879 MB, swap used 414 MB" "$J"'
fresh; mem 400000 200000; run 1000
check "M4 low RAM: one resource.ram, no swap line" '[ "$(n resource.ram)" = 1 ] && [ "$(n resource.swap)" = 0 ]'
fresh; mem 100000 200000; run 1000
check "M5 both low: one of each" '[ "$(n resource.ram)" = 1 ] && [ "$(n resource.swap)" = 1 ]'
run 1100
check "M6 rate-limited run adds no line" '[ "$(wc -l <"$J")" = 2 ]'
out=$(run 1100 --fact); check "M7 --fact unchanged" '[ "$out" = "swap high at $(date -d @1000 +%H:%M): top hogger (root) 100 MB" ]'
before=$(wc -l <"$J"); run 1200 --fact >/dev/null
check "M8 --fact writes no master-log line" '[ "$(wc -l <"$J")" = "$before" ]'
fresh; MASTER_LOG_CMD=/nonexistent run 1000; rc=$?
check "M9 missing master-log: row written, rc 0" '[ "$rc" = 0 ] && [ -s "$OUT" ]'
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"
fresh; MASTER_LOG_CMD=$T/bad run 1000; rc=$?
check "M10 failing master-log: row written, rc 0" '[ "$rc" = 0 ] && [ -s "$OUT" ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
