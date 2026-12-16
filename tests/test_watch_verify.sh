#!/usr/bin/env bash
# Tests for tools/watch-verify (#825): fake /proc values, fake router log,
# fake secretary and snap tools. Usage: bash tests/test_watch_verify.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export WV_STATE=$T/state WV_LOADAVG=$T/loadavg WV_MEMINFO=$T/meminfo WV_LOG=$T/work.log
export WV_HISTORY=$T/hist.jsonl WV_SAY=$T/say WV_SNAP=$T/snap WV_FREE="echo FREEOUT" TZ=UTC
export CALLS=$T/calls
printf '#!/bin/sh\nprintf "%%s\\n----\\n" "$*" >> "$CALLS"\n[ -e "$T_SAYFAIL" ] && exit 1\nexit 0\n' > "$T/say"
printf '#!/bin/sh\necho "/snaps/snap-1.png: 0 check(s) failed"\n' > "$T/snap"
chmod +x "$T/say" "$T/snap"
export T_SAYFAIL=$T/sayfail
WV=$ROOT/tools/watch-verify
echo "0.50 0.4 0.3 1/100 5" > "$WV_LOADAVG"
printf 'MemTotal:    1000000 kB\nMemAvailable: 800000 kB\n' > "$WV_MEMINFO"
echo '{"time":1,"workers":{"claude2":"idle","claude5":"busy"}}' > "$WV_HISTORY"
: > "$WV_LOG"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
run() { out=$(python3 -I "$WV" "$@" 2>&1); rc=$?; }
ncalls() { grep -c '^----$' "$CALLS" 2>/dev/null; true; }
: > "$CALLS"
NOW=1800000000

export WV_NOW=$NOW
run add 797 --when 'load>4' --for 2h
check "1 add registers a watch" '[ $rc -eq 0 ] && [[ "$out" == *"watching #797 for load>4"* ]]'
run list
check "2 list shows it live" '[[ "$out" == "#797 live"*"load>4"* ]]'
run add 797 --when 'load > 4'
check "3 same live watch twice is refused" '[ $rc -eq 1 ]'
run add 797 --when 'cpu>4'
check "4 unknown condition refused" '[ $rc -eq 2 ] && [[ "$out" == *"unknown condition"* ]]'
run add 797 --when 'load>4' --for 5x
check "5 bad --for refused" '[ $rc -eq 2 ]'
run add 797 --when 'ram>100%'
check "6 ram>100% refused" '[ $rc -eq 2 ]'

run check
check "7 no match: no comment" '[ $rc -eq 0 ] && [ "$(ncalls)" = 0 ]'

echo "9.10 5 3 1/100 5" > "$WV_LOADAVG"
printf '2026-12-16 10:00:00 router line one\n2026-12-16 10:01:00 router line two\n' > "$WV_LOG"
run check
check "8 match: one comment on #797 with facts" '[ "$(ncalls)" = 1 ] && grep -q "^say --as router #797 Evidence watch" "$CALLS" && grep -q "load 9.10 > 4" "$CALLS" && grep -q "FREEOUT" "$CALLS" && grep -q "router line two" "$CALLS" && grep -q "claude5: busy" "$CALLS" && grep -q "/snaps/snap-1.png" "$CALLS" && grep -q "UTC" "$CALLS"'
run check; run check
check "9 evidence once: later ticks post nothing" '[ "$(ncalls)" = 1 ]'
run list
check "10 list says fired" '[[ "$out" == "#797 fired"* ]]'

# ram
: > "$CALLS"
run add 800 --when 'ram>90%'
run check
check "11 ram 20% used: no match" '[ "$(ncalls)" = 0 ]'
printf 'MemTotal:    1000000 kB\nMemAvailable:  50000 kB\n' > "$WV_MEMINFO"
run check
check "12 ram 95% used: match" '[ "$(ncalls)" = 1 ] && grep -q "#800" "$CALLS" && grep -q "memory used 95.0%" "$CALLS"'

# log based: only lines newer than the watch
: > "$CALLS"
WV_NOW=$(date -u -d '2026-12-16 12:00:00' +%s)
export WV_NOW
run add 801 --when 'worker-paused claude3'
printf '2026-12-16 11:00:00 limit: #5 claude3 hit its usage limit, paused until x\n' > "$WV_LOG"
run check
check "13 old log line before the watch is ignored" '[ "$(ncalls)" = 0 ]'
printf '2026-12-16 12:05:00 limit: #5 claude4 hit its usage limit, paused until x\n' >> "$WV_LOG"
run check
check "14 other worker paused: no match" '[ "$(ncalls)" = 0 ]'
printf '2026-12-16 12:06:00 limit: #6 claude3 hit its usage limit, paused until y\n' >> "$WV_LOG"
run check
check "15 worker-paused NAME matches new line" '[ "$(ncalls)" = 1 ] && grep -q "#6 claude3" "$CALLS"'
: > "$CALLS"
run add 802 --when 'router-reason local busy'
printf '2026-12-16 12:07:00 #9 local busy: load high (9.1)\n' >> "$WV_LOG"
run check
check "16 router-reason TEXT matches" '[ "$(ncalls)" = 1 ] && grep -q "#802" "$CALLS" && grep -q "local busy: load high" "$CALLS"'

# expiry
: > "$CALLS"
run add 803 --when 'load>50' --for 1h
export WV_NOW=$((WV_NOW + 3599)); run check
check "17 before expiry: silent" '[ "$(ncalls)" = 0 ]'
export WV_NOW=$((WV_NOW + 5)); run check; run check
check "18 expired: one 'never happened' comment" '[ "$(ncalls)" = 1 ] && grep -q "never happened" "$CALLS"'

# post failure retries without a second capture
: > "$CALLS"; touch "$T_SAYFAIL"
run add 804 --when 'load>4'
run check
run list
check "19 comment failure: kept, flagged in list" '[[ "$out" == *"#804 fired"*"comment not sent yet"* ]]'
rm "$T_SAYFAIL"; echo "0.1 0 0 1/1 1" > "$WV_LOADAVG"
run check
check "20 retry posts the saved evidence (load 9.10 not 0.1)" '[ "$(ncalls)" = 2 ] && ! grep -q "load 0.1" "$CALLS" && tail -n +1 "$CALLS" | grep -c "#804" | grep -q 2'

# cancel, unreadable proc, no screenshot
: > "$CALLS"
run add 805 --when 'load>4'
run cancel 805
check "21 cancel drops live watch" '[[ "$out" == "cancelled 1"* ]]'
run add 806 --when 'load>4'
rm "$WV_LOADAVG"; run check
check "22 unreadable /proc: no match, no crash" '[ $rc -eq 0 ] && [ "$(ncalls)" = 0 ]'
echo "9 9 9 1/1 1" > "$WV_LOADAVG"; printf '#!/bin/sh\necho "skipped: no image"; exit 3\n' > "$T/snap"
run check
check "23 snap skipped: comment still posts, says so" '[ "$(ncalls)" = 1 ] && grep -q "not taken (skipped: no image)" "$CALLS"'

# run-ok: fake gh, polled at most once per 5 minutes
: > "$CALLS"
export WV_GH=$T/gh GHCALLS=$T/ghcalls WV_CHECK_DIR=$T/tools
mkdir -p "$T/tools"; : > "$GHCALLS"
printf '#!/bin/sh\necho "$*" >> "$GHCALLS"\ncat "$T_GHOUT"\n' > "$T/gh"
printf '#!/bin/sh\necho "CHECKRAN $*"\nexit 7\n' > "$T/tools/fakecheck"
chmod +x "$T/gh" "$T/tools/fakecheck"
export T_GHOUT=$T/ghout
ngh() { wc -l < "$GHCALLS"; }
echo '{"status":"in_progress","conclusion":""}' > "$T_GHOUT"
run add 717 --when 'run-ok 49865053741' --check "$T/tools/fakecheck claude5"
check "24 run-ok with --check registers" '[ $rc -eq 0 ]'
run add 718 --when 'run-ok abc'
check "25 run-ok needs a numeric id" '[ $rc -eq 2 ]'
run add 718 --when 'run-ok 1' --check /bin/true
check "26 --check outside the tools dir refused" '[ $rc -eq 2 ] && [[ "$out" == *"not an executable tool"* ]]'
run add 718 --when 'run-ok 1' --check "$T/tools/../tools/nothere"
check "27 --check missing tool refused" '[ $rc -eq 2 ]'
run check
check "28 run in progress: one gh call, no comment" '[ "$(ngh)" = 1 ] && [ "$(ncalls)" = 0 ] && grep -q "run view 49865053741" "$GHCALLS"'
export WV_NOW=$((WV_NOW + 120)); run check; run check
check "29 within 5 min: no second gh call" '[ "$(ngh)" = 1 ]'
echo '{"status":"completed","conclusion":"success"}' > "$T_GHOUT"
export WV_NOW=$((WV_NOW + 300)); run check
check "30 after 5 min: gh polled again, success posts once with check output and exit code" '[ "$(ngh)" = 2 ] && [ "$(ncalls)" = 1 ] && grep -q "#717" "$CALLS" && grep -q "ended with success" "$CALLS" && grep -q "CHECKRAN claude5" "$CALLS" && grep -q "exit code 7" "$CALLS"'
export WV_NOW=$((WV_NOW + 900)); run check
check "31 fired watch: no more gh calls, no second comment, check not rerun" '[ "$(ngh)" = 2 ] && [ "$(ncalls)" = 1 ]'
: > "$CALLS"; : > "$GHCALLS"
echo '{"status":"completed","conclusion":"failure"}' > "$T_GHOUT"
run add 719 --when 'run-ok 55' --check "$T/tools/fakecheck"
run check
check "32 run failed: comment says run failed, check not run" '[ "$(ncalls)" = 1 ] && grep -q "run failed" "$CALLS" && ! grep -q "CHECKRAN" "$CALLS"'
: > "$CALLS"; : > "$GHCALLS"
run add 720 --when 'load>4'
run check
check "33 other conditions never call gh" '[ "$(ngh)" = 0 ]'

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
