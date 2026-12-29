#!/bin/bash
# Test (#4025): weekly-rca-review runs on Tuesday only; run-rca-review skips an unchanged RCA (hash), skips a twin, files one card per recommendation.
R=$(cd "$(dirname "$0")/.." && pwd)
j=$R/modules/clock/user-jobs.d/weekly-rca-review
t=$R/tools/run-rca-review
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/bash\necho "$@" >>%s/units\n' "$T" >"$T/sd"; chmod +x "$T/sd"
WRR_DOW=3 SYSTEMD_RUN=$T/sd bash "$j" >/dev/null 2>&1
[ ! -e "$T/units" ] && ok "Wednesday: no run" || no "ran on Wednesday"
WRR_DOW=2 SYSTEMD_RUN=$T/sd bash "$j" >/dev/null 2>&1
grep -q run-rca-review "$T/units" && ok "Tuesday: unit started" || no "Tuesday did not start"
mkdir -p "$T/repo/wiki/rca"
echo "# RCA one" >"$T/repo/wiki/rca/0001-a.md"
echo "# RCA two" >"$T/repo/wiki/rca/0002-b.md"
echo "readme" >"$T/repo/wiki/rca/README.md"
printf '#!/bin/bash\ncat >/dev/null\necho "RECOMMEND: Check A | add a hook"\necho "RECOMMEND: Check B | add a test"\necho "noise line"\n' >"$T/model"
printf '#!/bin/bash\necho "$2 $3" >>%s/cards\ngrep -q "wiki/rca/" "$5" || echo NOCITE >>%s/cards\ncase "$3" in *"Check B"*) [ -e %s/twin ] && exit 3;; esac\nexit 0\n' "$T" "$T" "$T" >"$T/add"
chmod +x "$T/model" "$T/add"
run() { RCA_REVIEW_REPO=$T/repo RCA_REVIEW_STATE=$T/state RCA_REVIEW_REVIEWER=$T/model RCA_REVIEW_BOARD=$T/add bash "$t" "$@" >"$T/out" 2>&1; }
run --dry-run
[ ! -e "$T/cards" ] && [ ! -e "$T/state" ] && ok "dry run writes nothing" || no "dry run wrote"
run
[ "$(grep -c '^Parked' "$T/cards")" = 4 ] && ok "fake model: one card per recommendation (2 RCAs x 2)" || no "card count"
grep -q NOCITE "$T/cards" && no "card lacks RCA path" || ok "cards cite the RCA file"
rm "$T/cards"; run
[ ! -e "$T/cards" ] && ok "unchanged RCAs: nothing proposed again (hash)" || no "dedup failed"
echo "# RCA one, edited" >"$T/repo/wiki/rca/0001-a.md"; touch "$T/twin"
run
[ "$(grep -c '^Parked' "$T/cards")" = 2 ] && ok "edited RCA reviewed again" || no "edited RCA"
grep -q 'twin of an open card' "$T/out" && ok "twin skipped, run goes on" || no "twin"
[ "$(wc -l <"$T/state")" = 3 ] && ok "state keeps one hash per reviewed RCA" || no "state"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
