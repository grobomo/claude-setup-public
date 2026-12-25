#!/bin/bash
# #2988: rules files for parts tokens and security-digest (part of #1728).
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
check "token.expiring is 2" '[ "$(lvl tokens token.expiring)" = 2 ]'
check "token.unknown is 1" '[ "$(lvl tokens token.unknown)" = 1 ]'
check "digest.failed is 2" '[ "$(lvl security-digest digest.failed)" = 2 ]'
check "digest.posted is 0 (dropped)" '[ "$(lvl security-digest digest.posted)" = 0 ]'
export MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
python3 -I "$H/tools/master-log" add security-digest digest.posted 1 digest posted >/dev/null 2>&1
check "posted at level 1 stores one line" '[ "$(wc -l < "$MASTER_LOG_DIR/master.jsonl")" = 1 ]'
check "stored line is digest.posted" 'grep -q digest.posted "$MASTER_LOG_DIR/master.jsonl"'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
