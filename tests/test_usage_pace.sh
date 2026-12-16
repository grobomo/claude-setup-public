#!/bin/bash
# Tests for tools/usage-pace (#783): fake usage-limits.csv rows for
# each mode, a stale row, an empty weekly field, a missing file.
# Env: UP=path of the tool (default: this repo's), for mutants.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
UP=${UP:-$D/tools/usage-pace}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
unset PACE_TRIAGE PACE_LEAN_MIN PACE_LEAN_AHEAD PACE_LEAN_MAX PACE_STALE_MIN
export CLAUDE_USAGE_CSV=$T/u.csv
N=2000000000; export PACE_NOW=$N
W=604800  # one week in seconds
pass=0 fail=0
check() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
# row AGE-SEC 5H WEEKLY RESET-IN-SEC (empty = no reset field)
row() { printf '%s,%s,%s,%s\n' $((N-$1)) "$2" "$3" "${4:+$((N+$4))}"; }

out=$("$UP"); rc=$?
check "1 missing file: ok, missing, exit 0" '[ $rc -eq 0 ] && [ "$out" = "ok weekly=? elapsed=? missing" ]'
row 60 10 40 $((W/2)) > "$T/u.csv"
check "2 40% used, 50% gone: ok" '[ "$("$UP")" = "ok weekly=40% elapsed=50%" ]'
# gone PCT: reset-in seconds when PCT% of the week has gone
gone() { echo $(( (100-$1)*W/100 )); }
row 60 10 79 "$(gone 50)" > "$T/u.csv"
check "3 79% used, 50% gone: ok (under 80, pace 29)" '[ "$("$UP")" = "ok weekly=79% elapsed=50%" ]'
row 60 10 80 "$(gone 50)" > "$T/u.csv"
check "4 80% used, 50% gone: lean (80, pace 30)" '[ "$("$UP")" = "lean weekly=80% elapsed=50%" ]'
row 60 10 85 "$(gone 80)" > "$T/u.csv"
check "4a 85% used, 80% gone: ok (pace 5, not >5)" '[ "$("$UP")" = "ok weekly=85% elapsed=80%" ]'
row 60 10 86 "$(gone 80)" > "$T/u.csv"
check "4b 86% used, 80% gone: lean (pace 6)" '[ "$("$UP")" = "lean weekly=86% elapsed=80%" ]'
row 60 10 89 "$(gone 99)" > "$T/u.csv"
check "4c 89% used, 99% gone: ok (behind pace, under 90)" '[ "$("$UP")" = "ok weekly=89% elapsed=99%" ]'
row 60 10 90 "$(gone 99)" > "$T/u.csv"
check "4d 90% used, 99% gone: lean (>= 90 always)" '[ "$("$UP")" = "lean weekly=90% elapsed=99%" ]'
row 60 10 95 "$(gone 95)" > "$T/u.csv"
check "5 95% used, 95% gone: triage (cap, not pace)" '[ "$("$UP")" = "triage weekly=95% elapsed=95%" ]'
row 60 10 94 "$(gone 95)" > "$T/u.csv"
check "6 94% used, 95% gone: lean (>= 90), not triage" '[ "$("$UP")" = "lean weekly=94% elapsed=95%" ]'
row 60 10 89 "" > "$T/u.csv"
check "7 no reset field, 89%: ok (pace unknown)" '[ "$("$UP")" = "ok weekly=89% elapsed=?" ]'
row 60 10 90 "" > "$T/u.csv"
check "8 no reset field, 90%: lean" '[ "$("$UP")" = "lean weekly=90% elapsed=?" ]'
row 7300 10 99 $((W/2)) > "$T/u.csv"
check "9 row > 2 h old: ok + stale (fail open)" '[ "$("$UP")" = "ok weekly=99% elapsed=50% stale" ]'
{ row 120 10 97 $((W/2)); row 60 "" "" $((W/2)); } > "$T/u.csv"
check "10 empty weekly field: last good row used (lesson 271)" '[ "$("$UP")" = "triage weekly=97% elapsed=50%" ]'
{ row 120 10 20 $((W/2)); row 60 10 97 $((W/2)); } > "$T/u.csv"
check "11 newest row wins" '[[ "$("$UP")" == triage* ]]'
row 60 10 50 $((W/2)) > "$T/u.csv"
check "12 PACE_TRIAGE env lowers the cap" '[[ "$(PACE_TRIAGE=50 "$UP")" == triage* ]]'
check "12a PACE_LEAN_MAX env lowers the lean floor" '[[ "$(PACE_LEAN_MAX=50 "$UP")" == lean* ]]'
row 60 10 70 "$(gone 50)" > "$T/u.csv"
check "12b PACE_LEAN_MIN env: 70%, pace 20 -> lean" '[[ "$(PACE_LEAN_MIN=70 "$UP")" == lean* ]]'
row 60 10 85 "$(gone 80)" > "$T/u.csv"
check "12c PACE_LEAN_AHEAD=4: pace 5 -> lean" '[[ "$(PACE_LEAN_AHEAD=4 "$UP")" == lean* ]]'
printf 'garbage\n,,\n' > "$T/u.csv"
out=$("$UP"); rc=$?
check "13 only bad rows: ok, missing, exit 0" '[ $rc -eq 0 ] && [ "$out" = "ok weekly=? elapsed=? missing" ]'

echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
