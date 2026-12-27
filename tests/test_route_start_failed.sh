#!/bin/bash
# Offline tests for #1816: a launcher failure (empty CARD.out, an
# systemd-run error in CARD.err) is "start failed": not a parse error,
# not a card failure; 2 in a row alarm once and hold new starts (one
# probe per 10 min) until a run makes output. S=path: the router.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state" "$T/out"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'echo "[]"'
sh_ start 'echo "start $*" >>"$RT/log"
p=4${2//[^0-9]/}9; d=$RT/proc/$p; mkdir -p "$d"
printf "$p (a) b) S 1 $p $p 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-worker "$1" route-split-$3 >"$d/cmdline"; echo "$p 777"'
sh_ stop 'rm -rf "$RT/proc/$3"'
sh_ act 'true'
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
sh_ secretary 'echo "$*" >>"$RT/sec.log"'
sh_ unblock 'exit 0'
sh_ board 'echo "$*" >>"$RT/board.log"; echo "#777"'
sh_ body 'cat "$RT/card.txt"'
sh_ prfiles 'cat "$RT/prfiles.json"'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock XDG_STATE_HOME=$T/xdg
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS="claude2 claude3"
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export ROUTE_P0_GRACE_S=0 ROUTE_PROPOSE_ADD_WORKER=off
export ROUTE_CARDBODY_CMD=$T/bin/body ROUTE_BOARD_CMD=$T/bin/board ROUTE_PR_FILES_CMD=$T/bin/prfiles
echo "[]" >"$T/prfiles.json"; echo "x" >"$T/card.txt"; mkdir -p "$T/xdg/claude-setup"
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
: >"$T/limits.csv"
ERR='Failed to connect to user scope bus via local transport: Connection refused'
mk() {  # card 9 = P0 (Now) + 28 Verify p0 cards: a split is wanted
  local i out='{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'
  for ((i=0; i<27; i++)); do
    out+=",{\"number\":$((100+i)),\"status\":\"Verify\",\"prio\":0,\"pin\":false,\"state\":\"OPEN\",\"labels\":[\"worker-ok\",\"p0-of-9\"]}"
  done
  out+=',{"number":300,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok","p0-of-9","blocked"]}'
  echo "[$out]" >"$T/cards.json"
}
tick() { printf '{"card":9,"when":1}' >"$STATE_DIR/P0"
  OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); SEC=$(cat "$T/sec.log" 2>/dev/null); }
sql() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()' "$T/routes.db" "$1"; }
q() { python3 -I -c 'import sqlite3,sys
print(sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone()[0])' "$T/routes.db" "$1"; }
# a split that ended: its process is gone, its .out empty, its .err has the error
ended_split() { rm -rf "$T/proc"/*; : >"$T/out/split-9.out"; echo "$ERR" >"$T/out/split-9.err"
  sql "UPDATE splits SET state='running'"; }

mk; : >"$T/log"; tick
chk "S0 first tick starts a split" '[[ $LOG == *"--split 9"* ]]'
ended_split; : >"$T/log"; tick
chk "S1 empty .out + launcher .err -> start failed, not a parse error" \
  '[[ $OUT == *"start failed: $ERR"* && $OUT != *"no usable JSON"* ]]'
chk "S2 one failure: no alarm yet" '[[ -z $SEC ]]'
ended_split; : >"$T/log"; tick
chk "S3 second failure in a row -> one alarm with the .err line" \
  '[ "$(grep -c "Starts failing" "$T/sec.log")" = 1 ] && [[ $SEC == *"scope bus"* ]]'
: >"$T/log"; tick
chk "S4 new starts are held" '[[ $LOG != *"--split"* && $OUT == *"not started: 2 start failures"* ]]'
ended_split; tick
chk "S5 a third failure does not alarm again" '[ "$(grep -c "Starts failing" "$T/sec.log")" = 1 ]'
python3 -I -c 'import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["probe"]-=700; json.dump(d,open(p,"w"))' "$STATE_DIR/start-fails.json"
sql "DELETE FROM splits"; rm -rf "$T/proc"/*; : >"$T/log"; tick
chk "S6 after 10 min one probe start goes out" '[[ $LOG == *"--split 9"* ]]'
sql "DELETE FROM splits"; rm -rf "$T/proc"/*; : >"$T/log"; tick
chk "S7 only one probe per 10 min" '[[ $LOG != *"--split"* ]]'
# recovery: the probe made output -> hold lifted, counter reset
rm -rf "$T/proc"/*; sql "DELETE FROM splits"
sql "INSERT INTO splits(key, card, worker, started, pid, st, k, state) VALUES('9 1',9,'claude2',0,4242,0,4,'running')"
printf '{"result":"```json\\n{\\"cards\\": []}\\n```"}' >"$T/out/split-9.out"; : >"$T/out/split-9.err"
tick
chk "R1 a run with output resets the failure count" '[ ! -s "$STATE_DIR/start-fails.json" ] || ! grep -q "\"n\"" "$STATE_DIR/start-fails.json"'

# worker start failure: card 5 ran, its .out is empty, .err has the error
rm -f "$STATE_DIR/P0" "$STATE_DIR/start-fails.json" "$T/routes.db" "$T/sec.log"; rm -rf "$T/proc"/*
printf '[{"number":5,"status":"Now","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
wfail() { : >"$T/out/5.out"; echo "$ERR" >"$T/out/5.err"
  sql "INSERT OR REPLACE INTO routes(card, worker, started, pid, state, pr, st, miss) VALUES(5,'claude2',$(date +%s),0,'running','',0,0)"; }
OUT=$(python3 -I "$S" 2>&1)  # creates the db
wfail; : >"$T/log"; OUT=$(python3 -I "$S" 2>&1)
chk "W1 worker start failed: logged as start failed" '[[ $OUT == *"#5 claude2: start failed: $ERR"* ]]'
chk "W2 not counted as a card failure" '[[ $OUT != *"ended with no PR"* && "$(q "SELECT count(*) FROM fails")" = 0 ]]'
sql "DELETE FROM routes"; wfail; OUT=$(python3 -I "$S" 2>&1); SEC=$(cat "$T/sec.log" 2>/dev/null)
chk "W3 two in a row (any card) -> one alarm" '[ "$(grep -c "Starts failing" "$T/sec.log")" = 1 ]'
: >"$T/log"; sql "DELETE FROM routes"; sed -i 's/"Now"/"Queued"/' "$T/cards.json"; OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log")
chk "W4 held: card 5 is not started again" '[[ $LOG != *"start 5"* && $OUT == *"not started: 2 start failures"* ]]'
echo "$P passed, $F failed"; [ "$F" = 0 ]
