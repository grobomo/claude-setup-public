#!/usr/bin/env bash
# Tests for tools/report-reflection-cost (#1027): a fixed log, no
# network. S=path overrides the tool (mutation checks).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$HERE/tools/report-reflection-cost}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
has() { grep -qF -- "$2" <<<"$OUT" && ok || bad "$1: no '$2' in: $OUT"; }
hasnt() { grep -qF -- "$2" <<<"$OUT" && bad "$1: '$2' in: $OUT" || ok; }
export TODAY=2026-12-17 REFLECTION_DIR=$T
L=$T/costs.log
# 3 ok days, 12-14 failed (folder, no line), 12-13 no run,
# 12-01 outside the window, a bad line, 12-16 run twice (last wins)
mkdir -p "$T"/2026-12-{01,11,14,15,16,17}
cat > "$L" <<'EOF'
2026-12-01 05:01:00 sonnet 0.9000 opus 1.9000
2026-12-11 05:01:00 sonnet 0.2000 opus 0.4000
garbage line
2026-12-15 05:02:00 sonnet 0.3000 opus 0.5000
2026-12-16 05:03:00 sonnet 0.9000 opus 0.9000
2026-12-16 09:00:00 sonnet 0.1000 opus 0.6000
2026-12-17 05:04:00 sonnet 0.2000 opus 0.7000
EOF
OUT=$("$S"); rc=$?
[ "$rc" = 0 ] && ok || bad "rc $rc"
has runs "runs: 4 ok, 1 failed, 2 no run"
has failday "failed: 2026-12-14"
has sonnet "sonnet: mean \$0.20, max \$0.30/\$1"
has opus "opus: mean \$0.55, max \$0.70/\$2"
has perrun "per run: mean \$0.75, max \$0.90"
has total "total: \$3.00"
has failover "verdict: OVER"
hasnt near1 "near cap"
# no failed day, low costs -> ok
rmdir "$T/2026-12-14"
OUT=$("$S"); has okv "verdict: ok"
# a stage at 80% of its cap -> NEAR CAP and OVER
echo "2026-12-17 06:00:00 sonnet 0.1000 opus 1.6000" >> "$L"
OUT=$("$S"); has near "max \$1.60/\$2"; has near2 "near cap: opus"
has nearover "verdict: OVER"
# 79% is not near
echo "2026-12-17 07:00:00 sonnet 0.1000 opus 1.5800" >> "$L"
OUT=$("$S"); hasnt n79 "near cap"
# --days 1: only today
OUT=$("$S" --days 1); has d1 "runs: 1 ok, 0 failed, 0 no run"
has d1t "total: \$1.68"
# no log, no folders -> no data
OUT=$(REFLECTION_DIR=$T/none "$S"); has nodata "verdict: no data"
has none0 "runs: 0 ok, 0 failed, 7 no run"
"$S" --days x >/dev/null 2>&1; [ $? = 2 ] && ok || bad "bad arg rc"
"$S" --days 0 >/dev/null 2>&1; [ $? = 2 ] && ok || bad "zero rc"
"$S" --foo >/dev/null 2>&1; [ $? = 2 ] && ok || bad "unknown rc"
# the caps match what run-daily-reflection.py passes
R=$HERE/modules/claude/daily-reflection/run-daily-reflection.py
grep -q 'stage("sonnet", PATTERNS, out, 25, 1,' "$R" && ok || bad "sonnet cap drift"
grep -q 'stage("opus", PROPOSALS, out, 25, 2,' "$R" && ok || bad "opus cap drift"
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
