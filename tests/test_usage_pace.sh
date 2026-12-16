#!/bin/bash
# Tests for tools/usage-pace (#783): fake usage-limits.csv rows for
# each mode, a stale row, an empty weekly field, a missing file.
# Env: UP=path of the tool (default: this repo's), for mutants.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
UP=${UP:-$D/tools/usage-pace}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
unset PACE_TRIAGE PACE_AHEAD PACE_LEAN PACE_STALE_MIN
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
row 60 10 65 $((W/2)) > "$T/u.csv"
check "3 65% used, 50% gone: lean (ahead >10)" '[ "$("$UP")" = "lean weekly=65% elapsed=50%" ]'
row 60 10 60 $((W/2)) > "$T/u.csv"
check "4 60% used, 50% gone: ok (ahead =10, not >10)" '[ "$("$UP")" = "ok weekly=60% elapsed=50%" ]'
row 60 10 95 $((W/20)) > "$T/u.csv"
check "5 95% used, 95% gone: triage (cap, not pace)" '[ "$("$UP")" = "triage weekly=95% elapsed=95%" ]'
row 60 10 94 $((W/20)) > "$T/u.csv"
check "6 94% used, 95% gone: ok" '[ "$("$UP")" = "ok weekly=94% elapsed=95%" ]'
row 60 10 85 "" > "$T/u.csv"
check "7 no reset field, 85%: lean (fallback 80)" '[ "$("$UP")" = "lean weekly=85% elapsed=?" ]'
row 60 10 70 "" > "$T/u.csv"
check "8 no reset field, 70%: ok" '[ "$("$UP")" = "ok weekly=70% elapsed=?" ]'
row 7300 10 99 $((W/2)) > "$T/u.csv"
check "9 row > 2 h old: ok + stale (fail open)" '[ "$("$UP")" = "ok weekly=99% elapsed=50% stale" ]'
{ row 120 10 97 $((W/2)); row 60 "" "" $((W/2)); } > "$T/u.csv"
check "10 empty weekly field: last good row used (lesson 271)" '[ "$("$UP")" = "triage weekly=97% elapsed=50%" ]'
{ row 120 10 20 $((W/2)); row 60 10 97 $((W/2)); } > "$T/u.csv"
check "11 newest row wins" '[[ "$("$UP")" == triage* ]]'
row 60 10 50 $((W/2)) > "$T/u.csv"
check "12 PACE_TRIAGE env lowers the cap" '[[ "$(PACE_TRIAGE=50 "$UP")" == triage* ]]'
printf 'garbage\n,,\n' > "$T/u.csv"
out=$("$UP"); rc=$?
check "13 only bad rows: ok, missing, exit 0" '[ $rc -eq 0 ] && [ "$out" = "ok weekly=? elapsed=? missing" ]'

echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
