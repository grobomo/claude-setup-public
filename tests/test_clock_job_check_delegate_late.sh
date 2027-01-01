#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4863: the check-delegate-late clock job: one pain
# per late key, one measure line a day.
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d/check-delegate-late
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; ok() { echo "ok - $1"; }; no() { echo "FAIL - $1"; fail=1; }
printf '#!/bin/bash\necho "$@" >> $T/pain.log\n' > $T/pain; chmod +x $T/pain
L='{"key":"dl-0000000a","t":1000,"text":"Plan: a. Steps: 1. a"}'
echo "$L" > $T/delegate.jsonl
export T; export STATE_DIR=$T PAIN_RAISE_CMD=$T/pain
run() { NOW=$1 bash "$J"; }
run 1500
[ -e $T/pain.log ] && no "pain too early" || ok "no pain under 60 min"
run 5000
[ "$(grep -c delegate_pending_late $T/pain.log)" = 1 ] && ok "pain for late key" || no "pain: $(cat $T/pain.log)"
run 5100
[ "$(grep -c . $T/pain.log)" = 1 ] && ok "pain once per key" || no "pain repeated"
[ "$(grep -c . $T/delegate-measure.log)" = 1 ] && ok "one measure line" || no "measure"
run 100000
[ "$(grep -c . $T/delegate-measure.log)" = 2 ] && ok "next day, second line" || no "measure2"
exit $fail
