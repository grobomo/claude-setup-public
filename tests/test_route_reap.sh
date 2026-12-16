#!/bin/bash
# Offline tests for #809: tools/route-stop --reap kills what an ended
# route left behind in its session (real processes, no sudo).
# R=path overrides the tool (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-"$D/tools/route-stop"}
T=$(mktemp -d)
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
cleanup() { [ -s "$T/child" ] && kill -KILL "$(cat "$T/child")" 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
printf '#!/bin/bash\necho "$*" >>%s/aw.log\n' "$T" >"$T/aw"; chmod +x "$T/aw"
export AS_WORKER=$T/aw ROUTE_STOP_WAIT=1
# A route: its own session (setsid, like route-start), a leader that
# spawns $1 and exits at once. Prints the leader pid; child pid in $T/child.
route() {
  rm -f "$T/child"
  setsid bash -c "$1
echo \$! >$T/child; exit 0" >"$T/leader" 2>&1 &
  wait $!; for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$T/child" ] && break; sleep 0.2; done; sleep 0.3
}
leader() { # pid of the (gone) setsid leader = sid of the child
  awk '{sub(/^[^)]*\) /,""); print $4}' "/proc/$(cat "$T/child")/stat"
}
alive_() { [ -d "/proc/$1" ] && [ "$(awk '{sub(/^[^)]*\) /,""); print $1}' /proc/$1/stat)" != Z ]; }

route "sleep 300 &"
C=$(cat "$T/child"); L=$(leader)
chk "T1 setup: child outlives its leader" 'alive_ $C && [ ! -d /proc/$L ]'
OUT=$("$R" --reap claude2 809 "$L" 2>&1)
sleep 0.3
chk "T1 leftover child killed, count 1" '[ "$OUT" = "reaped 1" ] && ! alive_ $C'
chk "T1 worker asked to TERM it first" 'grep -q "^claude2 route-reap-809 kill -TERM -- $C" $T/aw.log'

route "(trap '' TERM; exec sleep 301) &"
C=$(cat "$T/child"); L=$(leader)
OUT=$("$R" --reap claude2 809 "$L" 2>&1)
sleep 0.3
chk "T2 child that ignores TERM is KILLed" '[ "$OUT" = "reaped 1" ] && ! alive_ $C'

OUT=$("$R" --reap claude2 809 99999999 2>&1)
chk "T3 normal route, nothing left: reaped 0" '[ "$OUT" = "reaped 0" ]'

route "sleep 302 &"
C=$(cat "$T/child")
OUT=$("$R" --reap claude2 809 1 2>&1)
chk "T4 a pid that is not this route's session leaves the child alone" 'alive_ $C'
kill "$C" 2>/dev/null
# T6: pid reused by a live non-route session leader with a member
setsid bash -c 'sleep 303 & echo $! >'$T/m'; wait' >/dev/null 2>&1 &
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$T/m" ] && break; sleep 0.2; done
M=$(cat "$T/m"); LP=$(awk '{sub(/^[^)]*\) /,""); print $4}' /proc/$M/stat)
: >"$T/aw.log"
OUT=$("$R" --reap claude2 809 "$LP" 2>&1); rc=$?
chk "T6 live non-route process: refused, nothing signalled" '[ $rc -eq 2 ] && alive_ $M && alive_ $LP && [ ! -s $T/aw.log ]'
kill "$M" "$LP" 2>/dev/null
OUT=$("$R" --reap claude9x 809 5 2>&1); rc=$?
chk "T5 bad worker refused" '[ $rc -ne 0 ]'
echo "pass=$P fail=$F"; [ "$F" = 0 ]
