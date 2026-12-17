#!/bin/bash
# Offline tests for #1168: limit_reset() must not park a worker for
# a day when a 5-hour limit reset was read just after its hour.
# S=path overrides the router (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
python3 -I - "$S" <<'PY'
import importlib.machinery, sys, datetime, zoneinfo
sys.dont_write_bytecode = True
m = importlib.machinery.SourceFileLoader("rc", sys.argv[1]).load_module()
Z = zoneinfo.ZoneInfo("America/Chicago")
def at(h, mi):
    return datetime.datetime(2026, 12, 17, h, mi, tzinfo=Z).timestamp()
F = 0
def chk(name, ok):
    global F
    print(("PASS  " if ok else "FAIL  ") + name)
    F += not ok
H5 = "You've hit your 5-hour limit - resets 12pm (America/Chicago)"
WK = "You've hit your weekly limit - resets 7pm (America/Chicago)"
chk("5h read 12:02: not limited", m.limit_reset(H5, at(12, 2)) == int(at(12, 2)))
chk("5h read 09:00: today 12:00", m.limit_reset(H5, at(9, 0)) == int(at(12, 0)))
chk("weekly read 19:30: tomorrow 19:00",
    m.limit_reset(WK, at(19, 30)) == int(at(19, 0)) + 86400)
chk("session read 12:02: not limited",
    m.limit_reset("You've hit your session limit - resets 12pm (America/Chicago)",
                  at(12, 2)) == int(at(12, 2)))
chk("plain text: None", m.limit_reset("done", at(9, 0)) is None)
sys.exit(1 if F else 0)
PY
