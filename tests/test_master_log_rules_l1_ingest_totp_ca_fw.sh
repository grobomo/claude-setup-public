#!/bin/bash
# #2997: rules files for l1-support, ingest, totp, private-ca, agent-firewall (part of #1728).
# Each kind goes through master_log_rules Filter; a missing file leaves the kind at its writer level.
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
lvl() { # part kind writer-level -> level the Filter gives (raiser stubbed)
  python3 -I - "$H" "$1" "$2" "$3" <<'P'
import sys, importlib.util
h, part, kind, wl = sys.argv[1:5]
sp = importlib.util.spec_from_file_location("mlr", h + "/modules/pain/master_log_rules.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
f = m.Filter(raiser=lambda ev, lv: None)
print(f.process({"part": part, "kind": kind, "level": int(wl), "subject": "s", "ts": "2026-01-01T00:00:00Z"})["level"])
P
}
t() { P=$1; K=$2; W=$3; E=$4; check "$K is $E" '[ "$(lvl "$P" "$K" "$W")" = "$E" ]'; }
t l1-support l1-support.triaged 0 1
t l1-support l1-support.failed 1 2
t ingest ingest.done 0 1
t ingest ingest.failed 1 2
t ingest ingest.verify_mismatch 1 2
t totp totp.approved 0 1
t totp totp.refused 1 2
t totp totp.failed 1 2
t private-ca ca.renewed 0 1
t private-ca ca.renew-failed 1 2
t agent-firewall agent-firewall.denied 1 2
echo "$pass passed, $fail failed"; [ $fail = 0 ]
