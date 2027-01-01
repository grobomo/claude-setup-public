#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline tests for #4810: with no p0-standby worker the split
# still runs once ROUTE_SPLIT_STARVE_S passed since the last
# split start. S=path overrides the router (mutations).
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

# P0 card 9 (Now) + N sub-cards p0-of-9 with the given status/labels
mk() {  # COUNT STATUS EXTRA_LABEL
  local i out=',{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'
  for ((i=0; i<$1; i++)); do
    out+=",{\"number\":$((100+i)),\"status\":\"$2\",\"prio\":0,\"pin\":false,\"state\":\"OPEN\",\"labels\":[\"worker-ok\",\"p0-of-9\"$3]}"
  done
  echo "[${out#,}]" >"$T/cards.json"
}
mk 27 Verify ""  # plus one blocked Queued card, so P0 is not over
sed -i 's/\]$/,{"number":300,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok","p0-of-9","blocked"]}]/' "$T/cards.json"
# both workers held for card 500 (not on the board): "assigned", not standby
mkdir -p "$STATE_DIR/ASSIGN"; echo 500 >"$STATE_DIR/ASSIGN/claude2"; echo 500 >"$STATE_DIR/ASSIGN/claude3"
t() {  # P0_AGE_S [LAST_SPLIT_AGE_S]
  rm -f "$STATE_DIR/split-empty.json" "$T/routes.db"; rm -rf "$T/proc"/*; : >"$T/log"
  printf '{"card":9,"when":%s}' "$(( $(date +%s) - $1 ))" >"$STATE_DIR/P0"
  if [ -n "${2:-}" ]; then python3 -I "$S" >/dev/null 2>&1; python3 -I - "$ROUTE_DB" "$2" <<'PY'
import sqlite3, sys, time
c = sqlite3.connect(sys.argv[1]); c.execute("DELETE FROM splits")
c.execute("INSERT INTO splits(key, card, worker, started, pid, st, k, state, made)"
          " VALUES('9 1', 9, 'claude2', ?, 0, 0, 1, 'done', 1)", (time.time() - int(sys.argv[2]),))
c.commit()
PY
  rm -rf "$T/proc"/*; : >"$T/log"; fi
  OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); export LOG; }
t 60
chk "A1 P0 1 min old, no standby -> wait" '[[ $OUT == *"no worker in p0-standby; wait"* && $LOG != *"--split"* ]]'
t 4000
chk "A2 P0 66 min old, never split, no standby -> starved split runs" '[[ $OUT == *"starved split (#4810)"* && $LOG == *"--split 9"* ]]'
t 4000 600
chk "A3 last split 10 min ago -> wait" '[[ $OUT == *"no worker in p0-standby; wait"* && $LOG != *"--split"* ]]'
t 4000 4000
chk "A4 last split 66 min ago -> starved split runs" '[[ $LOG == *"--split 9"* ]]'
ROUTE_SPLIT_STARVE_S=9000 t 4000
chk "A5 ROUTE_SPLIT_STARVE_S raises the limit" '[[ $LOG != *"--split"* ]]'
# #4810 fix 3: every worker busy (host load high) -> the next free
# worker is held for the split instead of taking a Queued card.
echo "99 99 99 1/200 999" >"$T/loadavg"
t 4000
chk "A6 all busy, starved -> reserve set, no split" '[[ $(cat "$STATE_DIR/split-reserve" 2>/dev/null) == "9 "* && $LOG != *"--split"* ]]'
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"
rm -f "$STATE_DIR/ASSIGN/claude2" "$STATE_DIR/ASSIGN/claude3"
sed -i 's/\]$/,{"number":301,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok","p0-of-9"]}]/' "$T/cards.json"
OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log")
chk "A7 load drops: claude2 held, split runs on it, claude3 takes #301" '[[ $OUT == *"claude2: held for the starved split"* && $LOG == *"claude2 --split 9"* && $LOG == *"claude3"*"301"* && ! -e $STATE_DIR/split-reserve ]]'
# #4810 fix 2: no split for 2 h while the planner posted -> p0 item
printf '[comment by a]\nPlan:\n- step A\n' >"$T/card.txt"; : >"$T/sec.log"
echo "99 99 99 1/200 999" >"$T/loadavg"
t 9000 9000
chk "A8 no split 150 min, a Plan posted -> p0 item with counts" '[[ $(cat "$T/sec.log") == *"split starved"*"1 new Plan"*"busy"* ]]'
t_keep() { OUT=$(python3 -I "$S" 2>&1); }
: >"$T/sec.log"; t_keep
chk "A9 same window -> no second item" '[[ ! -s $T/sec.log ]]'
# #4810 review fix 3: an early return (card cap) frees the held worker
echo "9 1" >"$STATE_DIR/split-reserve"
ROUTE_CARD_CAP=0 t 9000 9000
chk "A10 card cap return clears split-reserve" '[[ $OUT == *"card cap reached"* && ! -e $STATE_DIR/split-reserve ]]'
# same fix, backoff return: the Plan read fails inside the floor
echo "9 1" >"$STATE_DIR/split-reserve"
printf '{"9":{"plan":"x","t":%s}}' "$(date +%s)" >"$STATE_DIR/split-empty.json"
ROUTE_CARDBODY_CMD=false OUT=$(python3 -I "$S" 2>&1)
chk "A11 backoff return clears split-reserve" '[[ $OUT == *"Plan comment read failed"* && ! -e $STATE_DIR/split-reserve ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
