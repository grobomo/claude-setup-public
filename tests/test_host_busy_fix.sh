#!/bin/bash
# shellcheck shell=bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4848: host_busy(floor=True) ignores load but not low memory.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf 'MemAvailable: 1000000 kB\n' >"$T/mem"
printf 'MemAvailable: 100000 kB\n' >"$T/low"
echo "12.0 9 8 1/2 3" >"$T/load"
ROUTE_MEMINFO=$T/mem ROUTE_LOADAVG=$T/load ROUTE_MAX_LOAD=8 \
python3 -I - "$D/tools/route-cards-to-workers" "$T/low" <<'P' || exit 1
import importlib.machinery, os, sys
m = importlib.machinery.SourceFileLoader("r", sys.argv[1]).load_module()
bad = 0
def chk(name, ok):
    global bad
    print(("ok   " if ok else "FAIL ") + name)
    bad |= not ok
chk("load 12 blocks by default", "load high" in (m.host_busy() or ""))
chk("floor: load alone does not block", m.host_busy(floor=True) is None)
os.environ["ROUTE_MEMINFO"] = sys.argv[2]
chk("floor: low memory still blocks", "low on memory" in (m.host_busy(floor=True) or ""))
sys.exit(bad)
P
