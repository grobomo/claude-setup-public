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
S=$XDG_STATE_HOME/claude-setup/route-now.json   # the stamp (r.STATE)
# fake ssh (#1485): ROUTE_SSH prefix; prints $T/ssh.out, exits $T/ssh.rc, logs calls
printf '#!/bin/bash\necho "$@" >>%s/ssh.log\ncat %s/ssh.out 2>/dev/null\nexit $(cat %s/ssh.rc 2>/dev/null || echo 0)\n' "$T" "$T" "$T" >"$T/fakessh"
chmod +x "$T/fakessh"; export ROUTE_SSH=$T/fakessh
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
chk "T2b the pass wrote the stamp" '[ -s "$S" ]'

OUT=$("$R" 2>&1)
chk "T3 same ended run again within ROUTE_NOW_QUIET: no second pass" '[ "$(passes)" = 1 ] && grep -q "already passed" <<<"$OUT"'

rm -rf "$T/proc/4242" "$S"; : >"$T/passes"
db "INSERT INTO routes VALUES(12,'claude2',1,6666,'running','',5,0);"
"$R" >"$T/o1" 2>&1 & "$R" >"$T/o2" 2>&1 & wait
OUT=$(cat "$T/o1" "$T/o2")
chk "T4 two ended runs, two checks at once: one router pass" '[ "$(passes)" = 1 ]'

: >"$T/passes"; rm -f "$S"
OUT=$(ROUTE_ENABLED=0 "$R" 2>&1)
chk "T5 ROUTE_ENABLED off: no pass" '[ "$(passes)" = 0 ] && grep -q "not 1" <<<"$OUT"'

db "DELETE FROM routes WHERE card=12; UPDATE routes SET worker='claude5' WHERE card=10;"
printf 'vps2 claude5 1\n' >"$T/roster"
OUT=$(ROUTE_REMOTE=1 ROUTE_NOW_REMOTE=0 "$R" 2>&1)
chk "T6 remote worker (roster) with no local pid, remote check off: skipped" '[ "$(passes)" = 0 ] && [ "$OUT" = "route-now: no ended run" ]'
OUT=$("$R" 2>&1)
chk "T7 same row, ROUTE_REMOTE off (local worker): one pass" '[ "$(passes)" = 1 ]'

# T10 (#1186): production roster, ROUTE_REMOTE=1, one local + one
# remote worker. Ended local run -> pass; ended remote run -> none.
rm -f "$XDG_STATE_HOME"/claude-setup/route-now.json; : >"$T/passes"
printf 'local claude2 1\nvps2 claude5 1\n' >"$T/roster"
db "UPDATE routes SET worker='claude2' WHERE card=10; INSERT INTO routes VALUES(14,'claude5',1,8888,'running','',5,0);"
OUT=$(ROUTE_REMOTE=1 ROUTE_NOW_REMOTE=0 "$R" 2>&1)
chk "T10 remote check off: ended local run passes, remote skipped" '[ "$(passes)" = 1 ] && grep -q "10:4242" <<<"$OUT" && ! grep -q "14:8888" <<<"$OUT"'

rm -f "$ROUTE_DB" "$S"; : >"$T/passes"
OUT=$("$R" 2>&1); export RC=$?
chk "T8 no routes.db yet: no pass, rc 0" '[ $RC = 0 ] && [ "$(passes)" = 0 ]'

# T9: lock held -> quiet exit, rc 0 (since #3734 route-now stops
# before the router; before it the router said "another route run")
db "CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT, st INTEGER DEFAULT 0, miss INTEGER DEFAULT 0);
INSERT INTO routes VALUES(13,'claude2',1,7777,'running','',5,0);"
OUT=$(ROUTE_CMD="" flock "$ROUTE_DB.lock" timeout 30 "$R" 2>&1); export RC=$?
chk "T9 held lock with the real router: quiet exit, rc 0" '[ $RC = 0 ] && grep -q "lock held; retry next minute" <<<"$OUT"'

# T11-T14 (#1485): remote worker claude5 on vps2, row card 14 pid 8888 st 5
rm -f "$XDG_STATE_HOME"/claude-setup/route-now.json "$XDG_STATE_HOME/route-now.json" "$T/ssh.log"; : >"$T/passes"
db "DELETE FROM routes; INSERT INTO routes VALUES(14,'claude5',1,8888,'running','',5,0);
INSERT INTO routes VALUES(15,'claude6',1,9999,'running','',6,0);"
printf 'vps2 claude5 1\nvps2 claude6 1\n' >"$T/roster"
echo '{"user":"claude5","routes":[{"card":14,"state":"running","pid":8888,"start":5}]}' >"$T/ssh.out"
echo '{"user":"claude6","routes":[{"card":15,"state":"running","pid":9999,"start":6}]}' >>"$T/ssh.out"
OUT=$(ROUTE_REMOTE=1 "$R" 2>&1)
chk "T11 remote runs alive: no pass, one ssh for the host" '[ "$(passes)" = 0 ] && [ "$(wc -l <"$T/ssh.log")" = 1 ]'
echo '{"user":"claude5","routes":[]}' >"$T/ssh.out"
echo '{"user":"claude6","routes":[{"card":15,"state":"running","pid":9999,"start":6}]}' >>"$T/ssh.out"
OUT=$(ROUTE_REMOTE=1 "$R" 2>&1)
chk "T12 remote run ended: pass, only its card listed" '[ "$(passes)" = 1 ] && grep -q "14:8888" <<<"$OUT" && ! grep -q "15:9999" <<<"$OUT"'
rm -f "$XDG_STATE_HOME/route-now.json"; : >"$T/passes"; echo 255 >"$T/ssh.rc"
OUT=$(ROUTE_REMOTE=1 "$R" 2>&1); export RC=$?
chk "T13 ssh fails: no pass, rc 0" '[ $RC = 0 ] && [ "$(passes)" = 0 ]'
rm -f "$T/ssh.rc" "$T/ssh.log"
OUT=$(ROUTE_REMOTE=1 ROUTE_NOW_REMOTE=0 "$R" 2>&1)
chk "T14 ROUTE_NOW_REMOTE=0: no ssh, no pass" '[ "$(passes)" = 0 ] && [ ! -e "$T/ssh.log" ]'

# T15-T16 (#1485 fix): a failed host is skipped for 300 s; a local
# ended run is still reported while the host is skipped
rm -f "$XDG_STATE_HOME"/claude-setup/route-now.json "$T/ssh.log"; : >"$T/passes"
echo 255 >"$T/ssh.rc"
OUT=$(ROUTE_REMOTE=1 "$R" 2>&1)
OUT=$(ROUTE_REMOTE=1 "$R" 2>&1)
chk "T15 ssh failed: 2nd run within 300 s makes no ssh call" '[ "$(wc -l <"$T/ssh.log")" = 1 ]'
printf 'local claude2 1\nvps2 claude5 1\nvps2 claude6 1\n' >"$T/roster"
db "INSERT INTO routes VALUES(16,'claude2',1,6161,'running','',5,0);"
OUT=$(ROUTE_REMOTE=1 "$R" 2>&1)
chk "T16 host skipped: local ended run still reported" 'grep -q "16:6161" <<<"$OUT" && [ "$(wc -l <"$T/ssh.log")" = 1 ]'
rm -f "$T/ssh.rc"

# T17-T18 (#3734): lock held -> stamp kept, no pass, rc 0; then free
rm -f "$S"; : >"$T/passes"; printf 'local claude2 1\n' >"$T/roster"
db "DELETE FROM routes; INSERT INTO routes VALUES(17,'claude2',1,1717,'running','',5,0);"
touch "$ROUTE_DB.lock"; echo '{"ended":["0:1"],"at":1}' >"$S"; export OLD; OLD=$(cat "$S")
OUT=$(flock "$ROUTE_DB.lock" "$R" 2>&1); export RC=$?
chk "T17 run ended, lock held: message, stamp kept, no pass, rc 0" '[ $RC = 0 ] && [ "$OUT" = "route-now: lock held; retry next minute" ] && [ "$(cat "$S")" = "$OLD" ] && [ "$(passes)" = 0 ]'
OUT=$("$R" 2>&1)
chk "T17b lock free next call: one pass" '[ "$(passes)" = 1 ] && grep -q "17:1717" <<<"$OUT"'
rm -f "$S"; : >"$T/passes"
printf '#!/bin/bash\nexit 0\n' >"$T/ok"; chmod +x "$T/ok"
OUT=$(ROUTE_CMD=$T/ok "$R" 2>&1); export RC=$?
chk "T18 lock free, ROUTE_CMD exits 0: stamp written" '[ $RC = 0 ] && grep -q "17:1717" "$S"'
OUT=$(ROUTE_CMD=$T/ok "$R" 2>&1)
chk "T18b next call: already passed" 'grep -q "already passed" <<<"$OUT"'

# T19-T21 (#3833): a pain request (route-now runbook) forces one pass
# with no ended run, inside the quiet window; lock held keeps it.
# Production layout: the responder (DynamicUser) writes the request in
# its runtime dir; the done stamp is in the main user's state dir; its
# PAIN_CTL_DIR is private (0700) and unset here, so a ctl-dir read fails.
export PAIN_ROUTE_DIR=$T/run/pain-responder/route XDG_STATE_HOME=$T/state
mkdir -p "$PAIN_ROUTE_DIR" "$T/private/ctl"; chmod 700 "$T/private"; : >"$T/passes"
unset PAIN_CTL_DIR PAIN_ROUTE_DONE
db "DELETE FROM routes;"; echo '{"ended":["0:1"],"at":'"$(date +%s)"'}' >"$S"
echo "case c-7" >"$PAIN_ROUTE_DIR/route-now.req"
cp "$PAIN_ROUTE_DIR/route-now.req" "$T/private/ctl/"
export DONE=$T/state/pain/route-now.done
OUT=$(flock "$ROUTE_DB.lock" "$R" 2>&1); export RC=$?
chk "T19 request, lock held: no pass, request kept, no done" '[ $RC = 0 ] && grep -q "lock held" <<<"$OUT" && [ "$(passes)" = 0 ] && [ -f "$PAIN_ROUTE_DIR/route-now.req" ] && [ ! -e "$DONE" ]'
OUT=$("$R" 2>&1)
chk "T20 request newer than last pass, no ended run, quiet window: one pass, done stamp in state dir" '[ "$(passes)" = 1 ] && grep -q "pain request (case c-7)" <<<"$OUT" && grep -q "c-7" "$DONE" && [ ! -e "$PAIN_ROUTE_DIR/route-now.done" ]'
OUT=$("$R" 2>&1)
chk "T21 same request again: no second pass" '[ "$(passes)" = 1 ] && [ "$OUT" = "route-now: no ended run" ]'
rm "$PAIN_ROUTE_DIR/route-now.req"; touch "$T/private/ctl/route-now.req"
OUT=$("$R" 2>&1)
chk "T22 request only in the ctl dir: not read" '[ "$(passes)" = 1 ]'
unset PAIN_ROUTE_DIR XDG_STATE_HOME

echo "passed $P, failed $F"
[ "$F" = 0 ]
