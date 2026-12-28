#!/bin/bash
# #2317: worker-unsaved and data-wiped-baseline run with no args.
# Usage: bash tests/test_pain_producers_unsaved_wiped.sh
# R=path: tree to test (default: this repo; a mutated copy in tests).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-$D}
P=$R/modules/pain/producers
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
chk() { [ "$2" = "$3" ] && ok "$1" || no "$1 (got $2 want $3)"; }
S=$T/state; mkdir -p $S/data
printf 'a\nb NOT SAVED (x)\n' > $S/claude-work.log
o=$(STATE_DIR=$S python3 -I $P/worker-unsaved </dev/null)
chk "unsaved: default journal" "$(echo "$o" | grep -c 'NOT SAVED')" 1
STATE_DIR=$T/none python3 -I $P/worker-unsaved >/dev/null 2>&1
chk "unsaved: no journal exits 1" $? 1
printf 'a\nb\n' > $T/j
chk "unsaved: arg wins" "$(STATE_DIR=$S python3 -I $P/worker-unsaved $T/j | wc -l)" 2
printf 'xx' > $S/data/f1; printf 'yyy' > $S/data/f2
o=$(STATE_DIR=$S PAIN_DATA_DIR=$S/data python3 -I $P/data-wiped-baseline)
chk "wiped: PAIN_DATA_DIR default" "$o" '{"files": 2, "bytes": 5}'
echo '{"files": 9, "bytes": 90}' > $S/data-wiped-baseline.json
o=$(STATE_DIR=$S PAIN_DATA_DIR=$S/data python3 -I $P/data-wiped-baseline)
chk "wiped: default baseline file is high-water" "$o" '{"files": 9, "bytes": 90}'
o=$(STATE_DIR=$S python3 -I $P/data-wiped-baseline)
chk "wiped: state dir fallback" "$(echo "$o" | grep -c '"files": 9')" 1
STATE_DIR=$T/none python3 -I $P/data-wiped-baseline >/dev/null 2>&1
chk "wiped: no dir exits 1" $? 1
mkdir -p $T/in $T/empty
echo '{"files": 3, "bytes": 30}' > $T/in/data-wiped-baseline
o=$(STATE_DIR=$S PAIN_INPUTS_DIR=$T/in python3 -I $P/data-wiped-baseline $T/empty)
chk "wiped: PAIN_INPUTS_DIR default" "$o" '{"files": 3, "bytes": 30}'
o=$(STATE_DIR=$S PAIN_DATA_DIR=$T/empty PAIN_INPUTS_DIR=$T/in python3 -I $P/data-wiped-baseline)
chk "wiped: inputs dir wins over state dir" "$o" '{"files": 3, "bytes": 30}'
o=$(STATE_DIR=$S PAIN_DATA_DIR=$T/empty python3 -I $P/data-wiped-baseline)
chk "wiped: inputs dir unset reads state dir" "$o" '{"files": 9, "bytes": 90}'
echo '{"files": 1, "bytes": 1}' > $T/one
o=$(STATE_DIR=$S PAIN_DATA_DIR=$T/empty PAIN_INPUTS_DIR=$T/in python3 -I $P/data-wiped-baseline $T/empty $T/one)
chk "wiped: explicit arg only" "$o" '{"files": 1, "bytes": 1}'
mkdir -p $T/ln; ln -s $T/one $T/ln/data-wiped-baseline
STATE_DIR=$S PAIN_DATA_DIR=$T/empty PAIN_INPUTS_DIR=$T/ln python3 -I $P/data-wiped-baseline >/dev/null 2>&1
chk "wiped: symlink exits 1" $? 1
python3 -I $P/tool-crash >/dev/null 2>&1
chk "tool-crash: no args stays exit 1" $? 1
exit $fail
