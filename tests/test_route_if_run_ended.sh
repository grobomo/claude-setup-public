#!/bin/bash
# Offline tests for #1464: tools/route-if-run-ended starts one router
# pass when a local worker run has ended. Fake routes.db, fake /proc
# (ROUTE_PROC), fake router (ROUTE_CMD) that logs each pass.
# R=path overrides the tool (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-"$D/tools/route-if-run-ended"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export XDG_STATE_HOME=$T/state ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc
export ROUTE_ENABLED=1 ROUTE_REMOTE=0 ROUTE_ROSTER=$T/roster
mkdir -p "$T/proc/4242"
# a live run: pid 4242 with start time 777 (field 22)
echo "4242 (claude) S 1 4242 4242 0 -1 0 0 0 0 0 0 0 0 0 20 0 1 0 777 0" >"$T/proc/4242/stat"
# fake router: one log line per pass; holds the router's lock like the
# real one (flock -n, a second pass exits quietly)
printf '#!/bin/bash\nexec flock -n %s.lock bash -c "echo pass >>%s/passes; sleep 1"\n' "$ROUTE_DB" "$T" >"$T/rtr"
chmod +x "$T/rtr"; export ROUTE_CMD=$T/rtr
db() { python3 -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.executescript(sys.argv[2]); c.commit()' "$ROUTE_DB" "$1"; }
passes() { cat "$T/passes" 2>/dev/null | wc -l; }
db "CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT, st INTEGER DEFAULT 0, miss INTEGER DEFAULT 0);
INSERT INTO routes VALUES(10,'claude2',1,4242,'running','',777,0);
INSERT INTO routes VALUES(11,'claude3',1,5555,'review','',1,0);"

OUT=$("$R" 2>&1)
chk "T1 live run, a review row with a gone pid: no pass" '[ "$(passes)" = 0 ] && [ "$OUT" = "route-now: no ended run" ]'

echo "4242 (claude) S 1 4242 4242 0 -1 0 0 0 0 0 0 0 0 0 20 0 1 0 999 0" >"$T/proc/4242/stat"
OUT=$("$R" 2>&1)
chk "T2 reused pid (other start time) = ended: one pass" '[ "$(passes)" = 1 ] && grep -q "10:4242" <<<"$OUT"'

OUT=$("$R" 2>&1)
chk "T3 same ended run again within ROUTE_NOW_QUIET: no second pass" '[ "$(passes)" = 1 ] && grep -q "already passed" <<<"$OUT"'

rm -rf "$T/proc/4242" "$XDG_STATE_HOME/route-now.json"; : >"$T/passes"
db "INSERT INTO routes VALUES(12,'claude2',1,6666,'running','',5,0);"
"$R" >"$T/o1" 2>&1 & "$R" >"$T/o2" 2>&1 & wait
OUT=$(cat "$T/o1" "$T/o2")
chk "T4 two ended runs, two checks at once: one router pass" '[ "$(passes)" = 1 ]'

: >"$T/passes"; rm -f "$XDG_STATE_HOME/route-now.json"
OUT=$(ROUTE_ENABLED=0 "$R" 2>&1)
chk "T5 ROUTE_ENABLED off: no pass" '[ "$(passes)" = 0 ] && grep -q "not 1" <<<"$OUT"'

db "DELETE FROM routes WHERE card=12; UPDATE routes SET worker='claude5' WHERE card=10;"
printf 'vps2 claude5 1\n' >"$T/roster"
OUT=$(ROUTE_REMOTE=1 "$R" 2>&1)
chk "T6 remote worker (roster) with no local pid: skipped" '[ "$(passes)" = 0 ] && [ "$OUT" = "route-now: no ended run" ]'
OUT=$("$R" 2>&1)
chk "T7 same row, ROUTE_REMOTE off (local worker): one pass" '[ "$(passes)" = 1 ]'

# T10 (#1186): production roster, ROUTE_REMOTE=1, one local + one
# remote worker. Ended local run -> pass; ended remote run -> none.
rm -f "$XDG_STATE_HOME"/claude-setup/route-now.json; : >"$T/passes"
printf 'local claude2 1\nvps2 claude5 1\n' >"$T/roster"
db "UPDATE routes SET worker='claude2' WHERE card=10; INSERT INTO routes VALUES(14,'claude5',1,8888,'running','',5,0);"
OUT=$(ROUTE_REMOTE=1 "$R" 2>&1)
chk "T10 ROUTE_REMOTE=1: ended local run passes, remote skipped" '[ "$(passes)" = 1 ] && grep -q "10:4242" <<<"$OUT" && ! grep -q "14:8888" <<<"$OUT"'

rm -f "$ROUTE_DB" "$XDG_STATE_HOME/route-now.json"; : >"$T/passes"
OUT=$("$R" 2>&1); export RC=$?
chk "T8 no routes.db yet: no pass, rc 0" '[ $RC = 0 ] && [ "$(passes)" = 0 ]'

# T9: the real router obeys the lock: held -> it exits at once, rc 0
db "CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT, st INTEGER DEFAULT 0, miss INTEGER DEFAULT 0);
INSERT INTO routes VALUES(13,'claude2',1,7777,'running','',5,0);"
OUT=$(ROUTE_CMD="" flock "$ROUTE_DB.lock" timeout 30 "$R" 2>&1); export RC=$?
chk "T9 real router under a held lock: quiet exit, rc 0" '[ $RC = 0 ] && grep -q "another route run is active" <<<"$OUT"'

echo "passed $P, failed $F"
[ "$F" = 0 ]
