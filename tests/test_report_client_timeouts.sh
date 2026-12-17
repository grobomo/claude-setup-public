#!/usr/bin/env bash
# Tests for tools/report-client-timeouts (#959): a fixed log, no network.
# S=path overrides the tool (mutation checks).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$HERE/tools/report-client-timeouts}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
has() { grep -qF -- "$2" <<<"$OUT" && ok || bad "$1: no '$2' in: $OUT"; }
export NOW=1796860800 STATE_DIR=$T   # 2026-12-09 23:20 UTC; start is epoch ms
# 22:09 (start 1796854140) never arrived (90 s), 22:20 slow (ping ok), 22:30 offline, other line kinds, too old
{ echo '{"kind":"fetch-fail","start":1796854140000,"ms":90000,"online":1,"ping":0}'
  echo '{"kind":"fetch-fail","start":1796854800000,"ms":90000,"online":1,"ping":1}'
  echo '{"kind":"fetch-fail","start":1796854900000,"ms":30000,"online":0,"ping":0}'
  echo '{"msg":"a JS error","start":1796854900000}'
  echo '{"kind":"fetch-fail","start":1700000000000,"ms":5000,"online":1,"ping":0}'
  echo 'not json'; } > "$T/client-errors.jsonl"
OUT=$("$S" --hours 2); rc=$?
[ "$rc" = 0 ] && ok || bad "rc $rc"
has hour "12-09 22:00     3    2    1    1   90"
OUT=$("$S" --hours 2 | awk '{ if (length($0) > 50) print "LONG: " $0 }')
[ -z "$OUT" ] && ok || bad "line too long: $OUT"
OUT=$(STATE_DIR=$T/none "$S"); has nodata "(none)"
"$S" --hours x >/dev/null 2>&1; [ $? = 2 ] && ok || bad "bad arg rc"
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
