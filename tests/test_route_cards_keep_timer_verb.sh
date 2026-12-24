#!/bin/bash
# Offline test for #2646: keep_timer_named drops a title only when it
# removes a keep timer, not when it merely names one.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf 'clock.timer\tkeep\tc\ncleanups.timer\tkeep\tc\nrun-health-checks.timer\tfold\tw\nsnapshot-disk-fill.timer\tretire\tc\n' >"$T/t.tsv"
cat >"$T/run.py" <<'P'
import os, re, sys
src = open(sys.argv[1]).read()
a = src.index("KEEP_VERBS =")
b = src.index("\nsys.path.insert", a)
def env(k, d): return os.environ.get(k, d)
HERE = "."
exec(src[a:b])
print(keep_timer_named(sys.argv[2]) or "-")
P
export ROUTE_TIMERS_TSV=$T/t.tsv
F=0
t() { r=$(python3 -I "$T/run.py" "$S" "$2"); [ "$r" = "$3" ] && echo "ok $1" || { echo "FAIL $1: got $r"; F=1; }; }
t keep1 'Schedule page: list the clock lane jobs, and the health checks under run-health-checks' -
t keep2 'Delete the snapshot-disk-fill timer and service; cleanups runs the snapshot' -
t drop1 'Fold clock.timer into cleanups' clock
t drop2 'Delete cleanups.timer' cleanups
t drop3 'Remove the cleanups timer' cleanups
exit $F
