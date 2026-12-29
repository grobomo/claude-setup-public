#!/bin/bash
# Test (#3969): weekly-timing-review files one card per slow step on Wednesday only, never for a step without numbers.
R=$(cd "$(dirname "$0")/.." && pwd)
j=$R/modules/clock/user-jobs.d/weekly-timing-review
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/t"
printf '#!/bin/bash\necho 12.5\n' >"$T/t/measure-ci-per-merge"
printf '#!/bin/bash\necho null\n' >"$T/t/measure-merge-wait"
printf '#!/bin/bash\necho "reply: n=30 p95 45 max 90"\n' >"$T/t/measure-reply-wait"
chmod +x "$T/t"/*
printf '#!/bin/bash\necho "$1" >>%s/cards\ncat "$2" >>%s/cards\n' "$T" "$T" >"$T/add"; chmod +x "$T/add"
printf '#!/bin/bash\necho "w1   57%% gap  70m n=3"\necho "w2   40%% gap 120m n=2"\n' >"$T/t/measure-worker-busy"
printf '#!/bin/bash\necho "job runs p95 max timeout flag"\necho "snap 3 30 40 300"\n' >"$T/t/report-clock-job-times"
chmod +x "$T/t"/*
run() { TR_DOW=$1 TR_TOOLS=$T/t TR_BOARD=$T/add bash "$j" >/dev/null 2>&1; }
run 2; [ ! -e "$T/cards" ] && ok "Tuesday files nothing" || no "Tuesday filed"
run 3
[ "$(grep -c '^Speed up' "$T/cards")" = 3 ] && ok "top-3 cap: 4 steps with numbers give 3 cards" || no "card count"
grep -q 'Speed up worker-busy (120.0 idle min)' "$T/cards" && ok "worker-busy ranked by longest gap" || no "worker-busy missing"
grep -q 'clock-jobs' "$T/cards" && no "clock-jobs (0.5) outranked the cap" || ok "5th, smallest step cut by the cap"
grep -q 'Speed up reply-wait (45.0 wait min)' "$T/cards" && grep -q 'p95 45 max 90' "$T/cards" && ok "numbers in the card" || no "no numbers in card"
grep -q 'merge-wait' "$T/cards" && no "null step got a card" || ok "no-number step: no card"
grep -q 'Speed up ci-per-merge (12.5 CI min)' "$T/cards" && grep -q 'mix\|differ' "$T/cards" && ok "units in titles and body" || no "units"
# twin refusal (exit 3) on the first title skips it; exit 1 fails the job
rm -f "$T/cards"
printf '#!/bin/bash\necho "$1" >>%s/cards\n[ "$1" = "Speed up worker-busy (120.0 idle min)" ] && exit 3\nexit 0\n' "$T" >"$T/add3"; chmod +x "$T/add3"
TR_DOW=3 TR_TOOLS=$T/t TR_BOARD=$T/add3 bash "$j" >/dev/null 2>&1; rc=$?
[ $rc = 0 ] && [ "$(grep -c '^Speed up' "$T/cards")" = 3 ] && ok "exit 3 skips one card, job exits 0, others filed" || no "twin skip (rc=$rc)"
printf '#!/bin/bash\nexit 1\n' >"$T/add1"; chmod +x "$T/add1"
TR_DOW=3 TR_TOOLS=$T/t TR_BOARD=$T/add1 bash "$j" >/dev/null 2>&1 && no "exit 1 did not fail the job" || ok "exit 1 fails the job"
rm -f "$T/cards"
printf '#!/bin/bash\necho 0\n' >"$T/t/measure-ci-per-merge"
for x in reply-wait worker-busy; do printf '#!/bin/bash\n' >"$T/t/measure-$x"; done
printf '#!/bin/bash\necho "snap 3 30 40 300"\n' >"$T/t/report-clock-job-times"
run 3
[ "$(grep -c '^Speed up' "$T/cards")" = 1 ] && grep -q 'Speed up clock-jobs' "$T/cards" && ok "clock-jobs card from p95 seconds" || no "clock-jobs card"
rm -f "$T/cards"
printf '#!/bin/bash\necho "snap 3 0 0 300"\n' >"$T/t/report-clock-job-times"
run 3
[ ! -e "$T/cards" ] && ok "zero value: no card" || no "zero value filed a card"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
