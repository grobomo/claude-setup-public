#!/bin/sh
# Tests for checks/check-memory-pressure.py (#638): fixture
# meminfo, PSI, vmstat and cgroup v2 slice files.
# Usage: sh modules/monitoring/health-checks/tests/test_check_memory_pressure.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${CHECK:-$D/checks/check-memory-pressure.py}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export MEMINFO="$T/meminfo" PSI_MEMORY="$T/psi" VMSTAT="$T/vmstat"
export CGROUP_ROOT="$T/cg" MEMPRESS_STATE="$T/st/s.json"
export ROUTER_HISTORY="$T/h.jsonl" MEMPRESS_NOW=1000
export MASTER_LOG_CMD=true  # never the live master log (#2941)
W=$T/cg/user.slice/user-1002.slice
fails=0
psi() { # full_avg60
  printf 'some avg10=1.00 avg60=2.00 avg300=0 total=9\n' > "$T/psi"
  printf 'full avg10=0.50 avg60=%s avg300=0 total=5\n' "$1" >> "$T/psi"
}
ev() { # oom_kill oom_group_kill [slice dir]
  printf 'low 0\nhigh 3\nmax 0\noom 0\noom_kill %s\noom_group_kill %s\n' \
    "$1" "$2" > "${3:-$W}/memory.events"
}
reset() {
  rm -rf "$T/cg" "$T/st" "$T/h.jsonl"; mkdir -p "$W"
  : > "$T/cg/cgroup.controllers"
  printf 'MemTotal: 4000000 kB\nMemAvailable: 2048000 kB\n' > "$T/meminfo"
  printf 'pgpgin 5\npswpin 100\npswpout 7\n' > "$T/vmstat"
  psi 0.00; ev 0 0; echo 524288000 > "$W/memory.peak"
}
t() { # name want_rc want_text [arg]
  set +e; out=$(python3 "$S" ${4:-} 2>&1); rc=$?; set -e
  if [ "$rc" = "$2" ] && printf %s "$out" | grep -q -- "$3"
  then echo "ok   $1"
  else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
j() { # name python-expr on last history line (r)
  if python3 -c "import json,sys;r=json.loads(open(sys.argv[1]).readlines()[-1]);sys.exit(0 if ($2) else 1)" "$T/h.jsonl"
  then echo "ok   $1"; else echo "FAIL $1: $(tail -1 "$T/h.jsonl")"; fails=$((fails+1)); fi
}
reset
t "1 normal -> ok" 0 "^memory ok: avail 2000 MB, full avg60 0, swapin +0$"
j "1b history line" 'r["kind"]=="memory-pressure" and r["time"]==1000 and r["slices"]["user-1002.slice"]["peak_mb"]==500 and "workers" not in r'
printf 'pswpin 350\n' > "$T/vmstat"
t "1c swap-in delta" 0 "swapin +250"
psi 31.20
t "2 high PSI -> fail" 1 "^memory pressure: PSI full avg60 31.2>25 "
psi 25.00
t "2b at the limit -> ok" 0 "memory ok"
psi 9
t "2c own limit arg" 1 "PSI full avg60 9>5" 5
psi 0
ev 2 0
t "3 OOM delta -> fail, slice named" 1 "^memory pressure: oom_kill +2 user-1002.slice "
t "3b same count next run -> clear" 0 "memory ok"
ev 2 1
t "3c group kill counts too" 1 "oom_group_kill +1 user-1002.slice"
ev 0 0
t "4 counter reset to 0 -> no alert" 0 "memory ok"
ev 3 1; t "4a" 1 "oom_kill +3"; ev 1 1
t "4b reset then 1 kill -> delta 1" 1 "oom_kill +1 user-1002.slice"
rm "$T/psi"
t "5 missing PSI -> warning, rc 0" 0 "^memory ok: .*warning: no PSI"
ev 2 1
t "5b missing PSI, OOM still alerts" 1 "oom_kill +1"
reset; ev 7 0
t "6 first run ever: baseline, no card" 0 "memory ok"
N=$T/cg/user.slice/user-1003.slice; mkdir -p "$N"; ev 1 0 "$N"
t "7 new slice with a kill -> fail" 1 "oom_kill +1 user-1003.slice"
rm "$T/cg/cgroup.controllers"
t "8 cgroup v1 -> warning, rc 0" 0 "warning: no cgroup v2"
: > "$T/cg/cgroup.controllers"
t "8b back on v2: old counters kept" 0 "memory ok"
chmod 000 "$N/memory.events"
if [ "$(id -u)" != 0 ]; then t "9 unreadable slice -> warning" 0 "user-1003.slice events unreadable"; fi
chmod 644 "$N/memory.events"
t "10 bad limit arg -> fail-safe rc 0" 0 "^memory check warning" abc
echo '[1]' > "$MEMPRESS_STATE"
t "11 corrupt state -> baseline" 0 "memory ok"
n=$(python3 "$S" | wc -l)
[ "$n" = 1 ] && echo "ok   12 one output line" || { echo "FAIL 12: $n lines"; fails=$((fails+1)); }
[ "$fails" = 0 ] && echo "all memory-pressure tests passed" || { echo "$fails failed"; exit 1; }
