#!/bin/bash
# #4126: host_stats() reports inodes % from statvfs; the key is
# left out when f_files is 0. Fakes os.statvfs. L=path overrides.
L=${L:-$(cd "$(dirname "$0")/.." && pwd)/worker-launch}
F=0
run() { # args: f_files f_ffree
python3 -I - "$L" "$1" "$2" <<'P'
import importlib.machinery as m, importlib.util as u, sys, os, types, json
l = m.SourceFileLoader("wl", sys.argv[1]); s = u.spec_from_loader("wl", l)
wl = u.module_from_spec(s); l.exec_module(wl)
ff, fr = int(sys.argv[2]), int(sys.argv[3])
os.statvfs = lambda p: types.SimpleNamespace(f_blocks=1000, f_bfree=370, f_bavail=370, f_files=ff, f_ffree=fr)
print(json.dumps(wl.host_stats()))
P
}
ck() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; echo "      out: $out"; F=1; fi; }
q() { python3 -I -c "import json,sys;h=json.loads(sys.argv[1]);$2" "$1"; }
out=$(run 1000 0); ck "inodes full, bytes low: inodes 100, disk 63" 'q "$out" "assert h[\"inodes\"]==100 and h[\"disk\"]==63"'
out=$(run 1000 750); ck "25 percent used" 'q "$out" "assert h[\"inodes\"]==25"'
out=$(run 0 0); ck "f_files 0 omits the key, disk stays" 'q "$out" "assert \"inodes\" not in h and h[\"disk\"]==63"'
exit $F
