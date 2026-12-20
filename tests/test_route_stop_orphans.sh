#!/bin/bash
# Offline tests for #1400: tools/route-stop also stops orphans that left the
# route's process group (what `timeout` does): the leader's route-*.scope
# cgroup members, and the fallback (WORKER's processes whose parent is a
# systemd and that started after the leader). Real processes; the /proc
# the tool sees ($T/proc) holds only the test's own pids.
# R=path overrides the tool (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-"$D/tools/route-stop"}
T=$(mktemp -d)
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
ALL=""
cleanup() { for p in $ALL; do pkill -KILL -P "$p" 2>/dev/null; kill -KILL "$p" 2>/dev/null; done; rm -rf "$T"; }
trap cleanup EXIT
mkdir -p "$T/proc" "$T/x" "$T/cg/route-1400-1.scope"
printf '#!/bin/bash\nshift 2\n"$@"\n' >"$T/aw"; chmod +x "$T/aw"
# the leader: a script named as-worker (route_of reads argv[1]); it
# backgrounds a `timeout` burner (own group) and exits, as the burners did
printf '#!/bin/bash\ntimeout -k 1 60 sleep 60 & echo $! >%s/burner\nsleep 61\n' "$T" >"$T/x/as-worker"
printf '#!/bin/bash\nsleep 62 & while :; do wait; sleep 1; done\n' >"$T/x/systemd"; chmod +x "$T/x/as-worker" "$T/x/systemd"
ROUTE_REAP_UID=$(id -u)
export AS_WORKER=$T/aw ROUTE_STOP_WAIT=1 ROUTE_PROC=$T/proc ROUTE_REAP_UID ROUTE_CGROOT=$T/cg
alive_() { [ -d "/proc/$1" ] && [ "$(awk '{sub(/^[^)]*\) /,""); print $1}' /proc/$1/stat)" != Z ]; }
track() { for p in "$@"; do ALL="$ALL $p"; ln -sfn "/proc/$p" "$T/proc/$p"; done; }
stime() { awk '{sub(/^[^)]*\) /,""); print $20}' /proc/$1/stat; }
# start the leader in its own group; $1 = cgroup line for the fake leader dir
start_leader() {
  rm -f "$T/burner"; setsid bash "$T/x/as-worker" claude2 route-1400 >/dev/null 2>&1 & L=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$T/burner" ] && break; sleep 0.2; done
  B=$(cat "$T/burner"); ALL="$ALL $L"
  rm -rf "$T/proc/$L"; mkdir "$T/proc/$L"
  for f in stat cmdline; do ln -s "/proc/$L/$f" "$T/proc/$L/$f"; done
  echo "$1" >"$T/proc/$L/cgroup"
  # the burner is a child of timeout (a real orphan after the leader dies)
  BP=$(pgrep -P "$B" sleep); track "$B" "$BP"
}

# T1: scope: leader group killed; the burner (own group) is in the scope's cgroup.procs
start_leader "0::/route-1400-1.scope"
printf '%s\n%s\n%s\n' "$L" "$B" "$BP" >"$T/cg/route-1400-1.scope/cgroup.procs"
chk "T1 setup: burner is in its own process group" '[ "$(ps -o pgid= -p $B | tr -d " ")" != "$L" ] && alive_ $B'
OUT=$("$R" claude2 1400 $L "$(stime $L)" 2>&1); sleep 0.3
chk "T1 scope members stopped, count printed" '[ "$OUT" = "stopped
extra 2" ] && ! alive_ $B && ! alive_ $BP'

# T2: no scope (old run): fallback via a systemd parent, started after the leader
start_leader "0::/user.slice/user-1.slice/session-1.scope"
"$T/x/systemd" & S=$!; track "$S"; sleep 0.5; O=$(pgrep -P $S sleep); track "$O"
chk "T2 setup: orphan child of a systemd-named parent" 'alive_ $O'
OUT=$("$R" claude2 1400 $L "$(stime $L)" 2>&1); sleep 0.3
chk "T2 fallback: orphan stopped, systemd itself kept, count printed" '[ "$OUT" = "stopped
extra 1" ] && ! alive_ $O && alive_ $S'
kill $S 2>/dev/null

# T3: nothing extra -> output is only "stopped"
printf '#!/bin/bash\nsleep 63 & wait\n' >"$T/x/as-worker"
rm -f "$T/burner"; setsid bash "$T/x/as-worker" claude2 route-1400 >/dev/null 2>&1 & L=$!; ALL="$ALL $L"; sleep 0.5
rm -rf "$T/proc/$L"; mkdir "$T/proc/$L"; for f in stat cmdline; do ln -s "/proc/$L/$f" "$T/proc/$L/$f"; done
echo "0::/x/session-1.scope" >"$T/proc/$L/cgroup"
OUT=$("$R" claude2 1400 $L "$(stime $L)" 2>&1)
chk "T3 no orphans: plain 'stopped'" '[ "$OUT" = stopped ]'

# T4: a systemd child that started BEFORE the leader is not the route's: kept
"$T/x/systemd" & S=$!; track "$S"; sleep 0.5; O=$(pgrep -P $S sleep); track "$O"; sleep 0.3
rm -f "$T/burner"; setsid bash "$T/x/as-worker" claude2 route-1400 >/dev/null 2>&1 & L=$!; ALL="$ALL $L"; sleep 0.5
rm -rf "$T/proc/$L"; mkdir "$T/proc/$L"; for f in stat cmdline; do ln -s "/proc/$L/$f" "$T/proc/$L/$f"; done
echo "0::/x/session-1.scope" >"$T/proc/$L/cgroup"
OUT=$("$R" claude2 1400 $L "$(stime $L)" 2>&1)
chk "T4 older systemd child kept (started before the route)" '[ "$OUT" = stopped ] && alive_ $O'

# T5 (#1448): scope case uses the scope only: a later systemd orphan (some
# other route's) is kept even though it matches the fallback
printf '#!/bin/bash\ntimeout -k 1 60 sleep 60 & echo $! >%s/burner\nsleep 61\n' "$T" >"$T/x/as-worker"
start_leader "0::/route-1400-1.scope"
printf '%s\n%s\n%s\n' "$L" "$B" "$BP" >"$T/cg/route-1400-1.scope/cgroup.procs"
sleep 0.2; "$T/x/systemd" & S=$!; track "$S"; sleep 0.5; O=$(pgrep -P $S sleep); track "$O"
OUT=$("$R" claude2 1400 $L "$(stime $L)" 2>&1); sleep 0.3
chk "T5 scope: own members stopped, other orphan kept" '[ "$OUT" = "stopped
extra 2" ] && ! alive_ $B && alive_ $O'
kill $S 2>/dev/null

# T6 (#1448): no-scope fallback skips an orphan in another route-*.scope
start_leader "0::/user.slice/user-1.slice/session-1.scope"
"$T/x/systemd" & S=$!; track "$S"; sleep 0.5; O=$(pgrep -P $S sleep)
ALL="$ALL $O"; mkdir "$T/proc/$O"
for f in stat cmdline; do ln -s "/proc/$O/$f" "$T/proc/$O/$f"; done
echo "0::/route-1401-1.scope" >"$T/proc/$O/cgroup"
OUT=$("$R" claude2 1400 $L "$(stime $L)" 2>&1); sleep 0.3
chk "T6 fallback: orphan in another route's scope kept" '[ "$OUT" = stopped ] && alive_ $O'
kill $S 2>/dev/null

echo "pass=$P fail=$F"; [ "$F" = 0 ]
