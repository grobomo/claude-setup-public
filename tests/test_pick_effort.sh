#!/bin/bash
# Tests for tools/pick_effort.py (#4012): one case per rule.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
P="python3 -I $D/tools/pick_effort.py"
fail=0
t() { # name expected-level args...
  local n=$1 e=$2; shift 2
  local o; o=$($P "$@")
  if [ "${o%% *}" = "$e" ]; then echo "ok   $n"
  else echo "FAIL $n: got '$o'"; fail=1; fi
}
t r1-label-override max "effort:max" 10 "" 0
t r1-bad-label-ignored low "effort:bogus" 10 "" 0
t r2-two-fix-runs high "" 10 "" 2
t r3-risky-plan high "" 10 "change sudo rules" 0
t r4-one-fix-run medium "" 10 "" 1
t r5-big-size medium "" 300 "" 0
t r6-default low "" 10 "docs" 0
t r1-beats-r2 low "effort:low" 10 "" 3
n=$(python3 -I -c "import sys;sys.path.insert(0,'$D/tools');import pick_effort as p;print(len(p.efforts()))")
[ "$n" = 5 ] && echo "ok   efforts-read-from-route-start" || { echo "FAIL efforts: $n"; fail=1; }
exit $fail
