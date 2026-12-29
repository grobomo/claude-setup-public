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
run() { TR_DOW=$1 TR_TOOLS=$T/t TR_BOARD=$T/add bash "$j" >/dev/null 2>&1; }
run 2; [ ! -e "$T/cards" ] && ok "Tuesday files nothing" || no "Tuesday filed"
run 3
[ "$(grep -c '^Speed up' "$T/cards")" = 2 ] && ok "two cards (two steps have numbers)" || no "card count"
grep -q 'Speed up reply-wait (45.0)' "$T/cards" && grep -q 'p95 45 max 90' "$T/cards" && ok "numbers in the card" || no "no numbers in card"
grep -q 'merge-wait' "$T/cards" && no "null step got a card" || ok "no-number step: no card"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
