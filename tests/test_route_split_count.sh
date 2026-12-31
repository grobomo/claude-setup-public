#!/bin/bash
# Offline tests for #1514: the auto-split (#556) counts only p0-of-N cards
# a worker can still work on. S=path overrides the router (mutations).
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
r() { rm -f "$STATE_DIR/split-empty.json"; rm -rf "$T/routes.db" "$T/log" "$T/proc"/*; : >"$T/log"
  printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }

mk 27 Verify ""  # plus one blocked Queued card, so P0 is not over
sed -i 's/\]$/,{"number":300,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok","p0-of-9","blocked"]}]/' "$T/cards.json"; r
chk "S1 28 p0 cards in Verify, 2 standby -> split starts" '[[ $LOG == *"--split 9"* ]]'
mk 5 Queued ""; r
chk "S2 5 startable p0 cards -> no split" '[[ $LOG != *"--split"* ]]'
mk 28 Queued ',"blocked"'; r
chk "S3 28 blocked p0 cards -> split starts" '[[ $LOG == *"--split 9"* ]]'
# #1568: Now cards (waiting on a PR) are not supply.
# #1593: target startable >= standby + SPLIT_SPARE (5, decision 0241), capped by the hourly cap (6)
mk 7 Now ""; r
chk "N1 7 Now p0 cards, 2 standby -> split k=min(2+5,cap 6)=6" '[[ $LOG == *"--split 9 6"* ]]'
mk 1 Queued ""; r
chk "N2 1 startable Queued taken, 1 standby -> k=1+5=6" '[[ $LOG == *"--split 9 6"* ]]'
mk 5 Queued ""; r
chk "N3 workers took the cards -> reason line, no split" '[[ $OUT == *"split #9: no worker in p0-standby"* && $LOG != *"--split"* ]]'
mk 0 Queued ""; : >"$T/log"; printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
rm -f "$T/routes.db"; OUT=$(ROUTE_P0_SPLIT=off python3 -I "$S" 2>&1)
chk "N4 split off prints a reason" '[[ $OUT == *"split #9: off or a split just ended"* ]]'
# #1517: the split run ends with an empty list while a worker waits
end_split() {  # JSON cards text; the running split's process is gone
  rm -rf "$T/proc"/*; : >"$T/sec.log"
  printf '{"result":"nothing.\\n```json\\n%s\\n```"}' "$1" >"$T/out/split-9.out"
  echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
  OUT=$(python3 -I "$S" 2>&1); OUT2=$(python3 -I "$S" 2>&1); }
mk 27 Verify ""; sed -i 's/\]$/,{"number":300,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok","p0-of-9","blocked"]}]/' "$T/cards.json"; r
end_split '{\"cards\": []}'
chk "E1 empty split, worker in p0-standby -> one p0 item for the manager" \
  '[ "$(grep -c "^add-local p0 P0 #9: split found nothing; write P0 cards" "$T/sec.log")" = 1 ]'
chk "E2 the next tick does not queue it again" '[ "$(grep -c "^add-local.*split found nothing" "$T/sec.log")" = 1 ]'
r; rm -rf "$T/proc"/*; : >"$T/sec.log"; echo '{}' >"$STATE_DIR/p0-standby-seen.json"
printf '{"result":"```json\\n{\\"cards\\": []}\\n```"}' >"$T/out/split-9.out"
OUT=$(python3 -I "$S" 2>&1)
chk "E3 empty split, no worker in p0-standby -> no item" '[[ $OUT == *"empty result, no worker"* ]] && ! grep -q "split found nothing" "$T/sec.log"'
# #1593: a written card that names a file an open PR changes is skipped
echo '[{"number":55,"files":[{"path":"tools/busy-tool"}]}]' >"$T/prfiles.json"
r; : >"$T/board.log"
end_split '{\"cards\": [{\"title\": \"A\", \"body\": \"Plan: edit tools/busy-tool\"}, {\"title\": \"B\", \"body\": \"Plan: edit tools/free-tool\"}]}'
chk "O1 card overlapping open PR 55 waits on it (#4444)" 'grep -q "^add Queued A " "$T/board.log" && grep -qx "After: PR 55 --label p0-of-9" "$T/board.log" && [[ $OUT == *"filed after PR 55: A (part of #9): tools/busy-tool (PR 55)"* ]]'
chk "O2 the disjoint card is written (p0-of-9)" 'grep -q "^add Queued B (part of #9) Plan: edit tools/free-tool --label p0-of-9" "$T/board.log"'
echo "not json" >"$T/prfiles.json"; r; : >"$T/board.log"
end_split '{\"cards\": [{\"title\": \"C\", \"body\": \"Plan: edit tools/free-tool\"}]}'
chk "O3 open PR files unknown -> no card (fail closed)" '[ ! -s "$T/board.log" ] && [[ $OUT == *"open PR files unknown"* ]]'
echo "[]" >"$T/prfiles.json"
# #1593: ROUTE_CARD_CAP=0 is off: no run, so no card
mk 0 Queued ""; : >"$T/log"; printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
rm -f "$T/routes.db" "$STATE_DIR/split-empty.json"; : >"$T/board.log"; OUT=$(ROUTE_CARD_CAP=0 python3 -I "$S" 2>&1); LOG=$(cat "$T/log")
chk "C1 cap 0 -> no split run, no card" '[[ $LOG != *"--split"* && ! -s "$T/board.log" && $OUT == *"card cap reached (0 per"* ]]'
# #1593: the cap counts cards written in a rolling hour (6 by default)
seed() {  # AGE_S: 3 ended split runs of key "9 1000" (2 cards each), AGE_S ago
  python3 -I - "$ROUTE_DB" "$1" <<'PY'
import sqlite3, sys, time
c = sqlite3.connect(sys.argv[1]); t = time.time() - int(sys.argv[2])
c.execute("DELETE FROM splits")
for _ in range(3):
    c.execute("INSERT INTO splits(key, card, worker, started, pid, st, k, state, made)"
              " VALUES('9 1000', 9, 'claude2', ?, 0, 0, 1, 'done', 2)", (t,))
c.commit()
PY
}
w() { rm -f "$STATE_DIR/split-empty.json"; rm -rf "$T/proc"/*; : >"$T/log"; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
  OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
mk 27 Verify ""; sed -i 's/\]$/,{"number":300,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok","p0-of-9","blocked"]}]/' "$T/cards.json"
rm -f "$T/routes.db" "$STATE_DIR/split-cap-item.json"; w
seed 600; : >"$T/sec.log"; w; w
chk "W1 6 cards inside the hour -> no split run" '[[ $LOG != *"--split"* ]]'
chk "W2 ... and one p0 item over 2 ticks" '[ "$(grep -c "^add-local p0 P0 #9: card cap reached" "$T/sec.log")" = 1 ]'
seed 4000; w
chk "W3 same cards older than the hour -> split starts" '[[ $LOG == *"--split 9"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
