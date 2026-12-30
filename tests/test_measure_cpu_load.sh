#!/usr/bin/env bash
# Tests for tools/measure-cpu-load (#4185): delta, exec count, width.
# Usage: bash tests/test_measure_cpu_load.sh
# shellcheck disable=SC2016,SC2034
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
P=$T/proc; C=$T/cg
mkdir -p "$P/pressure" "$P/10" "$C/a.slice/busy.service" "$C/idle.service"
printf 'cpu  100 0 100 800 0 0 0 0\n' > "$P/stat"
printf '1.00 1.00 1.00 1/1 1\n' > "$P/loadavg"
printf 'some avg10=1.50 avg60=0.00 avg300=7.25 total=1\n' > "$P/pressure/cpu"
st() { printf '%s (%s) S 1 1 1 0 0 0 0 0 0 0 0 0 0 0 20 0 1 0 %s 0\n' "$1" "$2" "$3"; }
st 10 old 5 > "$P/10/stat"
echo 'usage_usec 1000000' > "$C/a.slice/busy.service/cpu.stat"
echo 'usage_usec 500' > "$C/idle.service/cpu.stat"
export CPU_PROC_ROOT=$P CPU_CGROUP_ROOT=$C CPU_SCAN_INTERVAL=0.1 CPU_CSV=$T/out/x.csv
(
  sleep 0.5
  echo 'usage_usec 4500000' > "$C/a.slice/busy.service/cpu.stat"
  mkdir -p "$P/20" "$P/21" "$P/22"
  st 20 "gh" 99 > "$P/20/stat"
  st 21 "gh" 100 > "$P/21/stat"
  st 22 "python3" 101 > "$P/22/stat"
  printf 'cpu  150 0 250 1000 0 0 0 0\n' > "$P/stat"
) &
out=$("$ROOT/tools/measure-cpu-load" 1.5 mylabel 2>&1); rc=$?
wait
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out"; fail=$((fail+1)); fi; }
check "1 exit 0" '[ $rc -eq 0 ]'
check "2 cgroup delta 3.5 s on top" '[[ "$(echo "$out" | grep -A1 "^cgroup")" == *"3.5 a.slice/busy.service"* ]]'
check "3 idle cgroup (no delta) not listed" '[[ "$out" != *idle.service* ]]'
check "4 gh counted twice, old not counted" '[[ "$out" == *"      2 gh"* && "$out" != *" old"* ]]'
check "5 PSI before/after shown" '[[ "$out" == *"1.50    7.25"* ]]'
check "6 sys percent 37.5 (150/400)" '[[ "$out" == *"sys% of cpu time: 37.5"* ]]'
check "7 table <= 38 columns" '[ -z "$(echo "$out" | awk "length>38")" ]'
check "8 CSV header + 1 row with label" '[ "$(wc -l < "$CPU_CSV")" = 2 ] && grep -q ",mylabel,1," "$CPU_CSV"'
check "9 CSV row has top cgroup, sys, exec" 'grep -q ",37.5,.*,a.slice/busy.service,3.5,gh,2$" "$CPU_CSV"'
"$ROOT/tools/measure-cpu-load" 0.2 >/dev/null 2>&1
check "10 second run appends, one header" '[ "$(wc -l < "$CPU_CSV")" = 3 ]'
out=$("$ROOT/tools/measure-cpu-load" abc 2>&1); rc=$?
check "11 bad SECONDS exits 2" '[ $rc -eq 2 ]'
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]
