#!/usr/bin/env bash
# Tests for tools/report-idle-minutes (#996): a fixed history, no network.
# S=path overrides the tool (mutation checks).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$HERE/tools/report-idle-minutes}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
has() { grep -qF -- "$2" <<<"$OUT" && ok || bad "$1: no '$2' in: $OUT"; }
export NOW=1796860800 ROUTER_HISTORY=$T/rh.jsonl
B=1796857200  # 1 h before NOW
row() { echo "{\"time\":$1,\"workers\":{\"a\":{\"state\":\"$2\"},\"b\":{\"state\":\"busy\"}}}"; }
# entries at 0, 5, 10 min; no-cards at 0 and 5 -> 5 + 5 = 10 min
{ row $B no-cards; row $((B+300)) no-cards; row $((B+600)) busy; } > "$T/rh.jsonl"
OUT=$("$S" --hours 2); rc=$?
[ "$rc" = 0 ] && ok || bad "rc $rc"
has a10 "a: 10 min"; has tot10 "total: 10 min"
case $OUT in *"b:"*) bad "busy worker listed";; *) ok;; esac
# a 60 min gap counts 10
{ row $B no-cards; row $((B+3600)) busy; } > "$T/rh.jsonl"
OUT=$("$S" --hours 2); has gap60 "a: 10 min"
# the last entry has no partner: adds nothing; bad lines skipped
{ row $B busy; row $((B+600)) no-cards; echo 'not json'; } > "$T/rh.jsonl"
OUT=$("$S" --hours 2); has last "total: 0 min"
# no entries / no file -> 0
: > "$T/rh.jsonl"; OUT=$("$S"); has empty "total: 0 min"
OUT=$(ROUTER_HISTORY=$T/none "$S"); has nofile "total: 0 min"
"$S" --hours x >/dev/null 2>&1; [ $? = 2 ] && ok || bad "bad arg rc"
"$S" --foo >/dev/null 2>&1; [ $? = 2 ] && ok || bad "unknown arg rc"
# the daily report (score-manager) carries the line
{ row $B no-cards; row $((B+300)) busy; } > "$T/rh.jsonl"
OUT=$(python3 -I -c '
import sys, importlib.util
sys.path.insert(0, sys.argv[1])
sp = importlib.util.spec_from_file_location("sm", sys.argv[1] + "/score-manager.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
print(m.score("o/r", 2, 1796860800, runner=lambda *a, **k: (_ for _ in ()).throw(OSError())))' "$HERE/modules/claude/daily-reflection" 2>&1)
has score "- info: empty-queue idle 5 min (a 5); target 0"
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
