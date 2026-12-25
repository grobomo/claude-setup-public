#!/bin/bash
# #2994: rules files for parts vps-builder and wiki-viewer (part of #1728).
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
lvl() { # part kind -> level the Filter gives (raiser stubbed)
  python3 -I - "$H" "$1" "$2" <<'P'
import sys, importlib.util
h, part, kind = sys.argv[1:4]
sp = importlib.util.spec_from_file_location("mlr", h + "/modules/pain/master_log_rules.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
f = m.Filter(raiser=lambda ev, lv: None)
print(f.process({"part": part, "kind": kind, "level": 1, "subject": "s", "ts": "2026-01-01T00:00:00Z"})["level"])
P
}
check "vps-builder.failed is 2" '[ "$(lvl vps-builder vps-builder.failed)" = 2 ]'
check "vps-builder.applied is 1" '[ "$(lvl vps-builder vps-builder.applied)" = 1 ]'
check "wiki-viewer.failed is 2" '[ "$(lvl wiki-viewer wiki-viewer.failed)" = 2 ]'
check "wiki-viewer.rendered is 1" '[ "$(lvl wiki-viewer wiki-viewer.rendered)" = 1 ]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
