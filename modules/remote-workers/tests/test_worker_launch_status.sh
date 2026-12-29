#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Non-root test of worker-launch status() (#717): the answer carries
# the newest STATE/status/*.json text. Imports the module, points STATE
# at a temp dir. L=path overrides the file (mutation checks).
L=${L:-$(cd "$(dirname "$0")/.." && pwd)/worker-launch}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/status"
status() { python3 -I -c '
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("wl", sys.argv[1]); s = u.spec_from_loader("wl", l)
wl = u.module_from_spec(s); l.exec_module(wl)
wl.STATE = sys.argv[2]; wl.cards = lambda: []
wl.status()' "$L" "$T"; }
F=0
ck() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; F=1; fi; }
o=$(status)
ck "S1 no status files: status null" '[[ $o == *"\"status\": null"* ]]'
printf '{"name":"w","time":1,"text":"old"}' >"$T/status/a.json"; touch -d '2 hours ago' "$T/status/a.json"
printf '{"name":"w","time":2,"text":"new"}' >"$T/status/b.json"
o=$(status)
ck "S2 newest status file returned" '[[ $o == *new* && $o != *old* ]]'
# #827: host cpu/ram/disk percents (0-100), small JSON
# #993: plus mem_mb, the total RAM in MB (an int > 0, not a percent)
ck "S3 host has cpu, ram, disk as 0-100 ints, mem_mb > 0" 'python3 -I -c "import json,sys;h=json.loads(sys.argv[1])[\"host\"];m=h.pop(\"mem_mb\");assert type(m) is int and m>0 and sorted(set(h)-{\"inodes\"})==[\"cpu\",\"disk\",\"ram\"] and all(type(v) is int and 0<=v<=100 for v in h.values())" "$o"'
mkdir -p "$T/p"; printf 'MemTotal: 1000 kB\nMemAvailable: 250 kB\n' >"$T/p/meminfo"
printf 'cpu 100 0 100 800 0 0 0 0\n' >"$T/p/stat"
h=$(python3 -I -c '
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("wl", sys.argv[1]); s = u.spec_from_loader("wl", l)
wl = u.module_from_spec(s); l.exec_module(wl)
wl.PROC = sys.argv[2]; print(wl.host_stats())' "$L" "$T/p")
ck "S4 fake /proc: ram 75, no cpu (no delta), disk present" '[[ $h == *"ram\": 75"* || $h == *"'"'"'ram'"'"': 75"* ]] && [[ $h != *cpu* ]] && [[ $h == *disk* ]]'
printf 'MemTotal: 2048000 kB\nMemAvailable: 1024000 kB\n' >"$T/p/meminfo"
h=$(python3 -I -c '
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("wl", sys.argv[1]); s = u.spec_from_loader("wl", l)
wl = u.module_from_spec(s); l.exec_module(wl)
wl.PROC = sys.argv[2]; print(wl.host_stats()["mem_mb"])' "$L" "$T/p")
ck "S5 #993 mem_mb = MemTotal in MB" '[ "$h" = 2000 ]'
exit $F
