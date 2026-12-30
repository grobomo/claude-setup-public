#!/bin/bash
# Offline tests for #3894: route, P0 borrow and assign overflow never
# start a card in Waiting on user or with an open secretary reminder,
# and log one skip line for each. S=path overrides the router (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
sh_ start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 route-$2 >"$d/cmdline"; echo "4$2 777"'
sh_ stop 'rm -rf "$RT/proc/$3"'
sh_ act 'echo "act $*" >>"$RT/log"'
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
sh_ secretary 'exit 0'
sh_ unblock 'exit 0'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock XDG_STATE_HOME=$T/xdg
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export ROUTE_P0_GRACE_S=0  # a mutated keep-rule stops the run at once
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS="w5 w4 w3 w6"
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
for w in w5 w4 w3 w6; do printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w"; done >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
export ROUTE_FLAGS=$T/flags.jsonl
c() { printf '{"number":%s,"status":"Queued","prio":%s,"pin":false,"state":"OPEN","labels":[%s]}' "$1" "$2" "$3"; }
ASG='"worker-ok","assign-of-100"'
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
# setup BORROW_MIN CARD_JSON...: P0 #1728 on; w6 assigned to #100 and busy on it
setup() {
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$STATE_DIR"/{P0,ASSIGN,p0-borrow.json} "$ROUTE_FLAGS"; : >"$T/log"
  unset ASSIGN_OVERFLOW_KEEP
  printf '{"card":1728,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  mkdir -p "$STATE_DIR/ASSIGN"; echo 100 >"$STATE_DIR/ASSIGN/w6"
  local now m=$1; shift
  ROUTE_WORKERS=w6 r0 "$(c 100 3 '"worker-ok"')"  # tick 1: w6 starts #100
  now=$(date +%s)
  printf '{"w5":%s,"w4":%s,"w3":%s}' "$((now - m * 60))" "$now" "$now" >"$STATE_DIR/p0-standby-seen.json"
  local IFS=,; printf '[%s]' "$(c 100 3 '"worker-ok"' | sed 's/Queued/Now/'),$*" >"$T/cards.json"; : >"$T/log"
}
r0() { printf '[%s]' "$1" >"$T/cards.json"; ROUTE_WORKERS=$ROUTE_WORKERS python3 -I "$S" >/dev/null 2>&1; }
n_starts() { grep -c "^start $1 " "$T/log"; }
export ROUTE_SECRETARY_DB=$T/secretary.db
python3 -I - "$ROUTE_SECRETARY_DB" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, issue INTEGER, status TEXT)")
c.executemany("INSERT INTO items(kind,issue,status) VALUES(?,?,?)",
              [("reminder", 52, "waiting"), ("reminder", 102, "waiting"),
               ("reminder", 53, "given"), ("alert", 54, "waiting")])
c.commit()
PY
WOK='"worker-ok"'
wou() { c "$@" | sed 's/"Queued"/"Waiting on user"/'; }
# normal route: no P0, no assigns
rm -rf "$T/routes.db" "$STATE_DIR"/{P0,ASSIGN}; : >"$T/log"
printf '[%s,%s,%s,%s]' "$(wou 51 0 "$WOK")" "$(c 52 0 "$WOK")" "$(c 53 3 "$WOK")" "$(c 54 3 "$WOK")" >"$T/cards.json"
ROUTE_WORKERS=w5 r
chk "R1 Waiting on user card not started" '[[ $LOG != *" 51"* ]]'
chk "R1 reminder card not started" '[[ $LOG != *" 52"* ]]'
chk "R1 skip line for Waiting on user" '[[ $OUT == *"#51 skipped: parked in Waiting on user (#3894)"* ]]'
chk "R1 skip line for reminder" '[[ $OUT == *"#52 skipped: open secretary reminder (#3894)"* ]]'
chk "R1 a given reminder does not hold #53" '[[ $LOG == *"start w5 53"* ]]'
chk "R1 #53 not logged as parked" '[[ $OUT != *"#53 skipped"* ]]'
# borrow: P0 on, w5 16 min in standby, only parked non-P0 cards
setup 16 "$(wou 51 3 "$WOK")" "$(c 52 3 "$WOK")"
r
chk "B1 borrow skips both parked cards" '[[ $LOG != *"start w5"* && $LOG != *"start w4"* && $LOG != *"start w3"* ]]'
chk "B1 skip lines logged" '[[ $OUT == *"#51 skipped: parked"* && $OUT == *"#52 skipped: open secretary"* ]]'
setup 16 "$(wou 51 3 "$WOK")" "$(c 52 3 "$WOK")" "$(c 9 3 "$WOK")"
r
chk "B2 control: unparked #9 is borrowed" '[[ $LOG == *"start w5 9"* ]]'
# overflow: w6 busy on #100; #102 has a reminder, #103 parked
setup 0 "$(c 101 3 "$ASG")" "$(c 102 3 "$ASG")" "$(wou 103 3 "$ASG")" "$(c 104 3 "$ASG")"
r
chk "V1 overflow never starts #102 or #103" '[[ $LOG != *" 102"* && $LOG != *" 103"* ]]'
chk "V1 overflow takes an unparked assign card" '[[ $OUT == *"w5: overflow #101 "* ]]'
chk "V1 skip lines logged" '[[ $OUT == *"#102 skipped: open secretary"* && $OUT == *"#103 skipped: parked"* ]]'
rm -rf "$STATE_DIR/ASSIGN"
echo "passed $P failed $F"; [ "$F" = 0 ]
