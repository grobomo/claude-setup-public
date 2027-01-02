#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for sample-host-resources.py (#5006): fields, group CPU
# delta, row cap, phone width, --show.
# Usage: bash tests/test_sample_host_resources.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/modules/monitoring/host-resources/sample-host-resources.py
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
P=$T/proc; C=$T/cg
mkdir -p "$P/pressure" "$C/a.slice/busy.service" "$C/idle.service"
echo '3.50 1.00 1.00 1/1 1' > "$P/loadavg"
for f in cpu memory io; do
  echo 'some avg10=1.00 avg60=42.50 avg300=3.00 total=1' > "$P/pressure/$f"
done
printf 'MemTotal: 2048000 kB\nMemAvailable: 512000 kB\n' > "$P/meminfo"
echo 'usage_usec 1000000' > "$C/a.slice/busy.service/cpu.stat"
echo 'usage_usec 500' > "$C/idle.service/cpu.stat"
export RES_PROC_ROOT=$P RES_CGROUP_ROOT=$C RES_DISK_PATH=$T RES_STATE=$T/st
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
RES_NOW=1000 python3 -I "$S" >/dev/null || bad "first sample"
# 30 s later busy used 15 s of CPU = 50% of one CPU.
echo 'usage_usec 16000000' > "$C/a.slice/busy.service/cpu.stat"
out=$(RES_NOW=1030 python3 -I "$S") || bad "second sample"
echo "$out" | grep -q ' 50.0% busy.service' && ok "group delta" || bad "group delta: $out"
echo "$out" | grep -q 'load 3.5 / ' && ok "load" || bad "load: $out"
echo "$out" | grep -q 'psi cpu 42.5 mem 42.5 io 42.5' && ok "psi" || bad "psi: $out"
echo "$out" | grep -q 'ram 500 of 2000 MB free' && ok "ram" || bad "ram: $out"
echo "$out" | grep -q '^disk [0-9]* MB free, [0-9]*% used' && ok "disk" || bad "disk: $out"
w=$(echo "$out" | awk 'length>38' | wc -l)
[ "$w" = 0 ] && ok "width" || bad "lines over 38: $out"
[ "$(python3 -I "$S" --show)" = "$out" ] && ok "--show" || bad "--show differs"
python3 -I - "$T/st/samples.jsonl" <<'PY' && ok "row fields" || bad "row fields"
import json, sys
r = [json.loads(x) for x in open(sys.argv[1])]
assert len(r) == 2 and "usage" not in r[-1], r
assert r[-1]["ram_avail_mb"] == 500 and r[-1]["psi_io"] == 42.5
PY
# Cap: 1500 old rows are cut to 1440 with the new one last.
for i in $(seq 1500); do echo '{"t": 1}'; done > "$T/st/samples.jsonl"
RES_NOW=1060 python3 -I "$S" >/dev/null
n=$(wc -l < "$T/st/samples.jsonl")
[ "$n" = 1440 ] && ok "cap 1440" || bad "cap: $n rows"
tail -1 "$T/st/samples.jsonl" | grep -q '"t": 1060' && ok "newest last" || bad "newest"
# Missing files: no crash, nulls.
RES_PROC_ROOT=$T/none RES_STATE=$T/st2 python3 -I "$S" >/dev/null && ok "missing proc" || bad "missing proc"
exit $fail
