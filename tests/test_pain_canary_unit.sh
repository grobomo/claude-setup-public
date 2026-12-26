#!/bin/bash
# Checks the canary wiring in the scorer unit (#3197).
# Optional arg: dir holding the two files (for mutations).
D=${1:-modules/pain/scorer}
U=$D/pain-scorer.service
T=$D/pain-scorer.tmpfiles.conf
f=0
chk() { grep -qE "$2" "$1" || { echo "FAIL $1: $2"; f=1; }; }
chk $U '^LoadCredential=pain-scorer-canary$'
# a path makes a missing file fatal (#3207)
grep -qE '^LoadCredential=pain-scorer-canary:' $U &&
  { echo "FAIL $U: canary credential has a path"; f=1; }
chk $U '^ReadWritePaths=.*(^|[ =])/run/pain-canary( |$)'
chk $T '^d /run/pain-canary 0755 pain-scorer pain-scorer -$'
chk $U '^LoadCredential=pain-scorer-github:'
# tick.py scans only with --canary (#3217)
chk $U '^ExecStart=.* --canary /run/pain-canary( |$)'
[ $f = 0 ] && echo "ok pain canary unit"
exit $f
