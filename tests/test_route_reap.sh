#!/bin/bash
# Offline tests for #809: tools/route-stop --reap kills every process the
# worker user owns after its route ended, --reap-orphans only old
# orphans (real processes, no sudo). The worker is modelled by me: the
# fake /proc ($T/proc) holds symlinks to only the test's own pids, so
# the shell and this script are never candidates.
# R=path overrides the tool (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-"$D/tools/route-stop"}
T=$(mktemp -d)
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
cleanup() { for p in $ALL; do pkill -KILL -P "$p" 2>/dev/null; kill -KILL "$p" 2>/dev/null; done; rm -rf "$T"; }
ALL=""
trap cleanup EXIT
mkdir -p "$T/proc" "$T/x"
# the mock as-worker really runs the kill (the real one does it as the worker)
printf '#!/bin/bash\necho "$*" >>%s/aw.log\nshift 2\n"$@"\n' "$T" >"$T/aw"; chmod +x "$T/aw"
printf '#!/bin/bash\nsleep 301 & wait\n' >"$T/x/as-worker"; chmod +x "$T/x/as-worker"
# a script, not a copy of sleep: on newer coreutils sleep is a multicall binary that picks the tool by its own name; a script's comm is its file name
printf '#!/bin/bash\nsleep 304 & wait\n' >"$T/x/systemd"; chmod +x "$T/x/systemd"
MYUID=$(id -u)
export AS_WORKER=$T/aw ROUTE_STOP_WAIT=1 ROUTE_PROC=$T/proc ROUTE_REAP_UID=$MYUID ROUTE_REAP_AGE=0
track() { for p in "$@"; do ALL="$ALL $p"; ln -sfn "/proc/$p" "$T/proc/$p"; done; }
alive_() { [ -d "/proc/$1" ] && [ "$(awk '{sub(/^[^)]*\) /,""); print $1}' /proc/$1/stat)" != Z ]; }
# spawn CMD in its own session (what Claude Code's Bash tool does), its
# parent gone at once: prints the pid.
orphan() { rm -f "$T/pid"; setsid bash -c "$* & echo \$! >$T/pid; exit 0" >/dev/null 2>&1
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$T/pid" ] && break; sleep 0.2; done; cat "$T/pid"; }

# T1: a Bash-tool child (own sid, not the route's) survives its leader
C=$(orphan "sleep 300"); track "$C"; sleep 0.3
chk "T1 setup: child has a session of its own, leader gone" 'alive_ $C && [ "$(ps -o sid= -p $C | tr -d " ")" != "$(ps -o sid= -p $$ | tr -d " ")" ]'
OUT=$("$R" --reap claude2 809 99999999 2>&1); sleep 0.3
chk "T1 child with its own sid killed, count 1" '[ "$OUT" = "reaped 1" ] && ! alive_ $C'
chk "T1 worker asked to TERM it" 'grep -q "^claude2 route-reap-809 kill -TERM -- $C" $T/aw.log'

# T2: ignores TERM -> KILL
C=$(orphan "(trap '' TERM; exec sleep 302)"); track "$C"
OUT=$("$R" --reap claude2 809 1 2>&1); sleep 0.3
chk "T2 child that ignores TERM is KILLed" '[ "$OUT" = "reaped 1" ] && ! alive_ $C'

# T3: another live route of the same worker, and its child, stay; a stray goes
bash "$T/x/as-worker" claude2 route-7 & L=$!; sleep 0.5
K=$(pgrep -P $L sleep); S=$(orphan "sleep 303"); track "$L" "$K" "$S"
OUT=$("$R" --reap claude2 809 1 2>&1); sleep 0.3
chk "T3 other live route and its child kept, stray killed" '[ "$OUT" = "reaped 1" ] && alive_ $L && alive_ $K && ! alive_ $S'
kill "$K" "$L" 2>/dev/null

# T4: allow-list (comm prefix) kept
"$T/x/systemd" & A=$!; track "$A"; sleep 0.5
OUT=$("$R" --reap claude2 809 1 2>&1)
chk "T4 allow-listed comm (systemd) kept" '[ "$OUT" = "reaped 0" ] && alive_ $A'
pkill -KILL -P "$A" 2>/dev/null; kill "$A" 2>/dev/null

# T5: another user's processes are never touched
C=$(orphan "sleep 305"); track "$C"
OUT=$(ROUTE_REAP_UID=$(( $(id -u) + 1 )) "$R" --reap claude2 809 1 2>&1)
chk "T5 other uid: reaped 0, child alive" '[ "$OUT" = "reaped 0" ] && alive_ $C'
# T6: --reap-orphans: old orphan goes, a young one and a child of a live parent stay
OUT=$(ROUTE_REAP_AGE=100000 "$R" --reap-orphans claude2 809 2>&1)
chk "T6 orphan younger than the limit kept" '[ "$OUT" = "reaped 0" ] && alive_ $C'
sleep 300 & Q=$!; track "$Q"
OUT=$("$R" --reap-orphans claude2 809 2>&1); sleep 0.3
chk "T6 old orphan killed; child of a live parent kept" '[ "$OUT" = "reaped 1" ] && ! alive_ $C && alive_ $Q'
kill "$Q" 2>/dev/null
OUT=$("$R" --reap claude9x 809 5 2>&1); rc=$?
chk "T7 bad worker refused" "[ $rc -ne 0 ]"
echo "pass=$P fail=$F"; [ "$F" = 0 ]
