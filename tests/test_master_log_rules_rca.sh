#!/bin/bash
# #2998: rca.opened and rca.overdue rules in cards.json (part of #1728).
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
lvl() { # kind level-in -> level the Filter gives (raiser stubbed)
  python3 -I - "$H" "$1" "$2" <<'P'
import sys, importlib.util
h, kind, lv = sys.argv[1:4]
sp = importlib.util.spec_from_file_location("mlr", h + "/modules/pain/master_log_rules.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
f = m.Filter(raiser=lambda ev, lv: None)
print(f.process({"part": "cards", "kind": kind, "level": int(lv), "subject": "s", "ts": "2026-01-01T00:00:00Z"})["level"])
P
}
check "rca.overdue is 2" '[ "$(lvl rca.overdue 1)" = 2 ]'
check "rca.opened is 1" '[ "$(lvl rca.opened 1)" = 1 ]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
