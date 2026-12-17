#!/usr/bin/env bash
# Tests #827: stat_rows() gives one row per server:
# "this server" and one per remote host, each "cpu / ram / disk".
# #921: a host with no usable data shows a reason, never bare "?".
# Fake /proc and STATE dirs, no live service.
# Usage: bash tests/test_comms_stat_rows.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/st PROC_DIR=$T/proc DISK_PATH=$T TZ=UTC
mkdir -p "$T/st/host-stats" "$T/proc"
printf 'cpu 100 0 100 800 0 0 0 0\n' > "$T/proc/stat"
printf 'MemTotal: 1000 kB\nMemAvailable: 600 kB\n' > "$T/proc/meminfo"
pass=0; fail=0
# rows JSON of stat_rows(now=$NOW), default 1000 (1970-01-01 00:16 UTC)
NOW=1000
rows() { python3 -I -c '
import importlib.util, json, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(json.dumps(m.stat_rows(now=float(sys.argv[2]))))' \
  "$ROOT/modules/comms-app/serve-comms-app.py" "$NOW"; }
check() { # name, python expr over r (list of rows)
  out=$(rows)
  if printf '%s' "$out" | python3 -I -c \
    'import json,sys; r=json.load(sys.stdin); sys.exit(0 if ('"$2"') else 1)'
  then echo "PASS  $1"; pass=$((pass+1))
  else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi
}
H=$T/st/host-stats
check "no host file: 2 rows, second server 'no data yet' (#921)" \
  'len(r)==2 and r[0]["k"]=="this server" and r[1]=={"k":"second server","v":"no data yet"}'
check "this server row has all three stats" \
  'r[0]["v"].startswith("cpu ") and " / ram 40% / disk " in r[0]["v"]'
echo '{"time":990,"cpu":12.4,"ram":40,"disk":55}' > "$H/VPS2.json"
check "fresh host: one line" \
  'len(r)==2 and r[1]=={"k":"second server","v":"cpu 12% / ram 40% / disk 55%"}'
echo '{"time":100,"cpu":1,"ram":2,"disk":3}' > "$H/VPS2.json"
check "stale host: 'no data since HH:MM' (#921)" \
  'len(r)==2 and r[1]=={"k":"second server","v":"no data since 00:01"}'
NOW=200000
check "stale since another day: date shown (#921)" \
  'r[1]=={"k":"second server","v":"no data since Jan 01 00:01"}'
NOW=1000
echo '{"time":990,"cpu":"x","ram":null}' > "$H/VPS2.json"
check "fresh but no stat at all: 'no data' (#921)" \
  'r[1]=={"k":"second server","v":"no data"}'
echo '{"time":-Infinity,"cpu":1}' > "$H/VPS2.json"
check "infinite time: 'no data yet', no crash (#921)" \
  'r[1]=={"k":"second server","v":"no data yet"}'
echo '{"time":NaN,"cpu":1}' > "$H/VPS2.json"
check "NaN time: 'no data yet', no crash (#921)" \
  'r[1]=={"k":"second server","v":"no data yet"}'
echo '[1,2]' > "$H/VPS2.json"
check "not an object: 'no data yet' (#921)" \
  'r[1]=={"k":"second server","v":"no data yet"}'
echo '{"time":990,"cpu":5,"disk":true}' > "$H/VPS2.json"
check "missing and bool stats show ?" \
  'r[1]["v"]=="cpu 5% / ram ? / disk ?"'
echo 'not json' > "$H/VPS2.json"
check "bad JSON: 'no data yet', no crash" \
  'len(r)==2 and r[1]["v"]=="no data yet"'
check "no row is ever bare ? for every stat (#921)" \
  'all(x["v"]!="cpu ? / ram ? / disk ?" for x in r[1:])'
echo '{"time":990,"cpu":1,"ram":2,"disk":3}' > "$H/VPS2.json"
echo '{"time":990,"cpu":7,"ram":8,"disk":9}' > "$H/AAA.json"
check "extra host: own row, sorted" \
  '[x["k"] for x in r]==["this server","AAA","second server"]'
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
