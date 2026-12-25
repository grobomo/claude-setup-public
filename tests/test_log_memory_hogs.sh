#!/usr/bin/env bash
# #1833: the hook skips under a claude -p ancestor (a worker runs these tests); force "not headless".
export SESSION_HEADLESS=0
# Tests #896: tools/log-memory-hogs. Fake /proc, meminfo and cgroup
# files: threshold, top-8 order, rate limit, rotate, facts line.
# Usage: bash tests/test_log_memory_hogs.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
L=${LMH:-$ROOT/tools/log-memory-hogs}
export PROC=$T/proc MEMINFO=$T/meminfo SLICES=$T/slices OUT=$T/out/h.jsonl
export MASTER_LOG_DIR=$T/ml   # never write the real master log
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mem() { printf 'SwapTotal: 524288 kB\nSwapFree: %s kB\nMemAvailable: %s kB\n' "$1" "$2" > "$MEMINFO"; }
proc() { mkdir -p "$PROC/$1"; printf 'Name:\t%s\nUid:\t%s\t0\t0\t0\nVmRSS:\t%s kB\nVmSwap:\t%s kB\n' "$2" "$3" "$4" "$5" > "$PROC/$1/status"; }
for i in 1 2 3 4 5 6 7 8 9 10; do proc "$i" "p$i" 0 $((i * 10240)) 0; done
proc 11 swapper 0 10240 204800   # biggest by rss+swap
mkdir -p "$PROC/self" "$SLICES/user-0.slice"; echo 1073741824 > "$SLICES/user-0.slice/memory.current"
printf 'anon 314572800\nfile 104857600\nshmem 10485760\nkernel 52428800\nslab 1\n' > "$SLICES/user-0.slice/memory.stat"
echo 700 > "$PROC/11/oom_score"
run() { NOW=$1 python3 -I "$L" "${@:2}"; }
rows() { [ -f "$OUT" ] && wc -l < "$OUT" || echo 0; }

mem 400000 900000   # swap 76% free, RAM fine
run 1000; out=$(rows); check "no row when memory is fine" '[ "$out" = 0 ]'
mem 100000 900000   # swap 19% free
run 1000; out=$(rows); check "row when swap free < 20%" '[ "$out" = 1 ]'
out=$(cat "$OUT")
check "top 8 only, biggest first" 'python3 -I -c "import json,sys; r=json.loads(sys.argv[1]); assert len(r[\"top\"])==8 and r[\"top\"][0][\"comm\"]==\"swapper\" and r[\"top\"][0][\"swap_mb\"]==200" "$out"'
check "slice memory.current in MB" 'python3 -I -c "import json,sys; assert json.loads(sys.argv[1])[\"slices\"]=={\"0\":1024}" "$out"'
check "slice_stat anon/file/shmem/kernel in MB" 'python3 -I -c "import json,sys; assert json.loads(sys.argv[1])[\"slice_stat\"]=={\"0\":{\"anon\":300,\"file\":100,\"shmem\":10,\"kernel\":50}}" "$out"'
check "oom_score of the top process; null when unreadable" 'python3 -I -c "import json,sys; t=json.loads(sys.argv[1])[\"top\"]; assert t[0][\"oom_score\"]==700 and t[1][\"oom_score\"] is None" "$out"'
run 1100; out=$(rows); check "rate limit: 2nd run in 5 min adds none" '[ "$out" = 1 ]'
run 1400; out=$(rows); check "after 5 min a new row" '[ "$out" = 2 ]'
mem 400000 200000   # RAM available 195 MB
run 2000; out=$(rows); check "row when MemAvailable < 300 MB" '[ "$out" = 3 ]'
MAX_BYTES=10 run 3000
check "rotate at the cap" '[ -f "$OUT.1" ] && [ "$(wc -l < "$OUT")" = 1 ]'
out=$(run 3100 --fact); check "fact: top comm, user, MB" '[ "$out" = "swap high at $(date -d @3000 +%H:%M): top swapper (root) 210 MB" ]'
out=$(run 3000 --fact); check "fact fresh within 1 h" '[ -n "$out" ]'
out=$(run 7000 --fact); check "no fact when row older than 1 h" '[ -z "$out" ]'
# older kernel: no "kernel" key -> slab + kernel_stack + pagetables
printf 'anon 0\nslab 2097152\nkernel_stack 1048576\npagetables 1048576\n' > "$SLICES/user-0.slice/memory.stat"
rm -f "$OUT"; run 9000; out=$(cat "$OUT")
check "slice_stat kernel fallback sums slab+stack+pagetables" 'python3 -I -c "import json,sys; assert json.loads(sys.argv[1])[\"slice_stat\"][\"0\"][\"kernel\"]==4" "$out"'
rm -f "$SLICES/user-0.slice/memory.stat"; rm -f "$OUT"; run 9500; out=$(cat "$OUT")
check "no memory.stat: row still written, slice_stat empty" 'python3 -I -c "import json,sys; assert json.loads(sys.argv[1])[\"slice_stat\"]=={}" "$out"'
out=$(OUT=$T/none run 3000 --fact); check "no fact without a file" '[ -z "$out" ]'
# the session-facts hook shows the line
mkdir -p "$T/p" "$T/st"
out=$(NOW=3100 PACE_CMD='' MEMHOGS_CMD=$L STATE_DIR=$T/st HOME=$T PROJECT_DIR=$T/p SYSTEMCTL_CMD=true sh "$ROOT/modules/claude/continuous-work/show-session-facts.sh" </dev/null 2>&1)
check "show-session-facts prints the line" 'case "$out" in *"- swap high at "*"top swapper (root) 210 MB"*) true;; *) false;; esac'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
