#!/usr/bin/env bash
# Tests for tools/report-no-cards-causes (#939): a fixed history, no network.
# S=path overrides the tool (mutation checks).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$HERE/tools/report-no-cards-causes}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
has() { grep -qF -- "$2" <<<"$OUT" && ok || bad "$1: no '$2' in: $OUT"; }
export NOW=1796860800 ROUTER_HISTORY=$T/rh.jsonl
# beats 10 min apart (600 s each); the last one lasts until NOW
{ echo '{"time":1796859600,"workers":{"a":{"state":"no-cards","why":{"B":[3,[1,2,3]],"D":[1,[9]]}},"b":{"state":"busy"}}}'
  echo '{"time":1796860200,"workers":{"a":{"state":"no-cards","why":{"B":[3,[1,2,3]]}},"b":{"state":"p0-standby","why":{"G":[1,[4]]}}}}'
  echo '{"time":1796860300,"workers":{"a":{"state":"no-cards"},"c":{"state":"no-cards","why":{}}}}'
  echo 'not json'; } > "$T/rh.jsonl"
OUT=$("$S" --hours 1); rc=$?
[ "$rc" = 0 ] && ok || bad "rc $rc"
# a: 600 s (B, D) + 100 s (B) + 500 s (?); c: 500 s, empty why (?)
# = 1700 s no-cards = 0.5 h
has total "no-cards total    0.5"
# split by count (#1533): beat 1 B 3 : D 1 -> B 450, D 150; beat 2 B 100
# B 550 = 32 %, D 150 = 9 %, ? 1000 = 59 %; seen: B 700 = 41 %, D 35 %
has B "B manager label   0.2   32%   41%"
has D "D parent of sub   0.0    9%   35%"
has unknown "? no reason log   0.3   59%   59%"
OUT=$("$S" --hours 1)
sums=$(printf '%s\n' "$OUT" | awk '/[0-9]%/ {gsub(/%/,""); s+=$(NF-1)} END {print s}')
[ "$sums" -ge 99 ] && [ "$sums" -le 101 ] && ok || bad "share sums to $sums"
OUT=$("$S" --hours 1 | awk '{ if (length($0) > 38) print "LONG: " $0 }')
[ -z "$OUT" ] && ok || bad "line over 38 cols: $OUT"
OUT=$(ROUTER_HISTORY=$T/none "$S"); has nodata "no no-cards time"
"$S" --hours x >/dev/null 2>&1; [ $? = 2 ] && ok || bad "bad arg rc"
"$S" --foo >/dev/null 2>&1; [ $? = 2 ] && ok || bad "unknown arg rc"
# 2 cards B + 1 card C = 67/33; A present takes the whole beat (#1533)
{ echo '{"time":1796860200,"workers":{"a":{"state":"no-cards","why":{"B":[2,[1,2]],"C":[1,[3]]}}}}'
  echo '{"time":1796860500,"workers":{"a":{"state":"no-cards","why":{"A":[0,[]],"B":[5,[1]]}}}}'
  echo '{"time":1796860600,"workers":{"a":{"state":"no-cards","why":{"B":[0,[]],"C":["x",[]]}}}}'
} > "$T/rh2.jsonl"
OUT=$(ROUTER_HISTORY=$T/rh2.jsonl "$S" --hours 1)
# 300 s B2:C1 = B 200 C 100; 100 s A; last 200 s B:C 1:1 = 100 each
# total 600 s: B 300 = 50 %, C 200 = 33 %, A 100 = 17 %; seen B 600 = 100 %, C 500 = 83 %
has two-to-one-B "B manager label   0.1   50%  100%"
has C "C blocked         0.1   33%   83%"
has A "A none queued     0.0   17%   17%"
# old reader still reads old and new rows
OUT=$(python3 -I -c '
import sys; sys.path.insert(0,sys.argv[1])
from router_history import worker_states as w
print(sorted(w(open(sys.argv[2]), 0, 1796860800).items()))' "$HERE/modules/claude/daily-reflection" "$T/rh.jsonl")
has states "('no-cards', 1700)"
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
