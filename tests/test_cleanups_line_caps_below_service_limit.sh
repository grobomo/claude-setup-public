#!/bin/bash
# Test (#2625, part of #1728): no run-cleanups.sh line cap may reach
# the cleanups.service TimeoutStartSec. A line cap at or above the
# service limit never fires: systemd kills the whole run first, and
# the later jobs in the list are lost. Reads both files, edits neither.
# Env (tests/mutation): CLEANUPS_DIR dir holding both files.
D=$(cd "$(dirname "$0")/.." && pwd)
C=${CLEANUPS_DIR:-"$D/modules/monitoring/cleanups"}
python3 -I - "$C/run-cleanups.sh" "$C/cleanups.service" <<'PY'
import re, sys

MULT = {"s": 1, "m": 60, "h": 3600, "d": 86400}
# #2623 lowers the clock-user-jobs line cap (50m today) below the
# service limit. Until it is merged, this one line may keep 50m.
PENDING = {"clock-user-jobs": 3000}


def secs(v):
    m = re.fullmatch(r"(\d+)(s|m|min|h|d)?", v)
    if not m:
        raise ValueError("bad duration %r" % v)
    u = {"min": "m"}.get(m.group(2), m.group(2) or "s")
    return int(m.group(1)) * MULT[u]


svc = open(sys.argv[2]).read()
m = re.search(r"^TimeoutStartSec=(\S+)", svc, re.M)
if not m:
    print("FAIL  no TimeoutStartSec in cleanups.service")
    sys.exit(1)
limit = secs(m.group(1))
print("service limit %ds" % limit)
body = open(sys.argv[1]).read()
heredoc = re.search(r"<<JOBS\n(.*?)\nJOBS\n", body, re.S)
if not heredoc:
    print("FAIL  no JOBS heredoc in run-cleanups.sh")
    sys.exit(1)
fails = n = 0
for line in heredoc.group(1).splitlines():
    f = line.split()
    if len(f) < 3:
        continue
    n += 1
    cap = secs(f[2])
    if cap < limit:
        print("PASS  %s cap %ds < %ds" % (f[0], cap, limit))
    elif PENDING.get(f[0]) == cap:
        print("SKIP  %s cap %ds is allowed until #2623 is merged" % (f[0], cap))
    else:
        print("FAIL  %s cap %ds >= service limit %ds" % (f[0], cap, limit))
        fails += 1
if n == 0:
    print("FAIL  no job lines found")
    sys.exit(1)
print("lines %d, failed %d" % (n, fails))
sys.exit(1 if fails else 0)
PY
