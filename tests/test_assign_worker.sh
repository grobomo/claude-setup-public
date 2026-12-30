#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline tests for #3384: tools/assign-worker and the router assignment (W only N or assign-of-N, never P0; no one else on N).
# S=path overrides the router (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'if [ "$1" = --open ]; then cat "$RT/open.json"; exit; fi
cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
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
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
printf 's\t1\tclaude3\tpass=yes\t5s\tpassed 3 failed 0\n' >>"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

export ROUTE_WORKERS="claude2 claude3"
HB=$STATE_DIR/router-heartbeat.json
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
reset() { rm -rf "$T/routes.db" "$T/proc"/* "$HB"; : >"$T/log"; echo '[]' >"$T/open.json"; }
printf '{"card":1728,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
q='"status":"Queued","prio":0,"pin":false,"state":"OPEN"'
P1728='{"number":1728,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'

# assign-worker writes the file and one log line per call
J=$STATE_DIR/claude-work.log
"$D/tools/assign-worker" claude2 20 >/dev/null
chk "W1 assign file holds the card" '[ "$(cat "$STATE_DIR/ASSIGN/claude2")" = 20 ]'
chk "W2 one log line" '[ "$(grep -c "claude2 assigned to #20" "$J")" = 1 ]'

# Card 20 (not P0) and a p0-of-1728 card queued
echo "[$P1728,{\"number\":20,$q,\"labels\":[\"worker-ok\"]},{\"number\":21,$q,\"labels\":[\"worker-ok\",\"p0-of-1728\"]}]" >"$T/cards.json"
reset; r
chk "P1 assigned W starts N despite the P0" '[[ $LOG == *"start claude2 20"* ]]'
chk "P2 W never starts the p0-of-1728 card" '[[ $LOG != *"start claude2 21"* ]]'
chk "P3 other worker never starts N" '[[ $LOG != *"start claude3 20"* && $LOG == *"start claude3 21"* ]]'

# An assign-of-20 card goes to W only
echo "[$P1728,{\"number\":22,$q,\"labels\":[\"worker-ok\",\"assign-of-20\"]},{\"number\":21,$q,\"labels\":[\"worker-ok\",\"p0-of-1728\"]}]" >"$T/cards.json"
reset; r
chk "P4 W starts the assign-of-N card" '[[ $LOG == *"start claude2 22"* ]]'
chk "P5 other worker never starts assign-of-N" '[[ $LOG != *"start claude3 22"* ]]'

# Idle assigned W: N in Now, only P0 cards left, W has an orphan PR with changes
echo "[$P1728,{\"number\":20,\"status\":\"Now\",\"prio\":0,\"pin\":false,\"state\":\"OPEN\",\"labels\":[\"worker-ok\"]}]" >"$T/cards.json"
reset
printf '[{"number":12,"url":"u/pull/12","head":"h1","branch":"claude2/5-x","worker":"claude2","card":5,"bodytag":"t"}]' >"$T/open.json"
printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"","changes":true,"ask_at":%s}]' "$(date +%s)" >"$T/prs/5"
r
st=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["workers"]["claude2"]["state"])' "$HB" 2>&1)
chk "I1 idle assigned W: heartbeat state assigned" '[ "$st" = assigned ]'
pn=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["workers"]["claude2"].get("assign"))' "$HB" 2>&1)
chk "I4 heartbeat holds the assigned card (#3439)" '[ "$pn" = 20 ]'
chk "I2 no split run for W" '[[ $LOG != *"claude2"*"--split"* ]]'
chk "I3 no fix-up of another card PR" '[[ $LOG != *"start claude2 5 --fix"* ]]'

# --clear removes the pin, one log line
"$D/tools/assign-worker" --clear claude2 >/dev/null
chk "C1 clear removes the assign file" '[ ! -e "$STATE_DIR/ASSIGN/claude2" ]'
chk "C2 one clear log line" '[ "$(grep -c "claude2 unassigned" "$J")" = 1 ]'
reset
printf '[{"number":12,"url":"u/pull/12","head":"h1","branch":"claude2/5-x","worker":"claude2","card":5,"bodytag":"t"}]' >"$T/open.json"
r
chk "C3 unassigned W fixes its orphan PR again" '[[ $LOG == *"start claude2 5 --fix"* ]]'

# dl-91bcff01: P0 pass keeps an assigned W on its assign-of-N card
export ROUTE_P0_GRACE_S=0
"$D/tools/assign-worker" claude2 20 >/dev/null
echo "[$P1728,{\"number\":22,$q,\"labels\":[\"worker-ok\",\"assign-of-20\"]}]" >"$T/cards.json"
reset; echo '[]' >"$T/open.json"; r
chk "G1 tick 1 starts W on assign-of-20" '[[ $LOG == *"start claude2 22"* ]]'
r
chk "G2 tick 2 does not stop W on its assign card" '[[ $OUT != *"claude2: p0 -> save, stop, free"* ]]'
"$D/tools/assign-worker" --clear claude2 >/dev/null
r
chk "G3 unassigned: tick 3 stops W on assign-of-20" '[[ $OUT == *"#22 claude2: p0 -> save, stop, free"* ]]'

# #3439: assign-worker makes the assign-of-N label; split_make adds an assign item with it
PL=$T/label.log
printf '#!/bin/bash\necho "$*" >>"%s"\n' "$PL" >"$T/bin/gh"; chmod +x "$T/bin/gh"
ASSIGN_LABEL_CMD=$T/bin/gh REPO=o/r "$D/tools/assign-worker" claude2 20 >/dev/null
chk "L1 assign-worker makes the assign-of-20 label" 'grep -q "^assign-of-20 -R o/r" "$PL"'
sh_ board 'echo "$*" >>"$RT/board.log"; echo "#777"'
sh_ body 'printf "Card #9: t\n\n[comment by u]\n[L4] Plan: x\n"'
sh_ prfiles 'echo "[]"'
export ROUTE_CARDBODY_CMD=$T/bin/body ROUTE_BOARD_CMD=$T/bin/board ROUTE_PR_FILES_CMD=$T/bin/prfiles
"$D/tools/assign-worker" --clear claude2 >/dev/null
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"
reset; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"; : >"$T/board.log"; mkdir -p "$T/out"
# #3469: a title from the planner's item_lines() (number cut off)
GT=$(python3 -I -c 'import importlib.machinery as m,sys
s=m.SourceFileLoader("spr",sys.argv[1]).load_module()
it={"step":"Gen job","title":"x","files":["a"],"accept":"y","assign_of":20,"problem":"p","found":"f","approach":"a"}
print(s.item_lines(it,1)[0].split(". ",1)[1])' "$D/modules/runner/start-planner-run")
printf '{"result":"```json\\n%s\\n```"}' '{\"cards\": [{\"title\": \"Assign job\", \"body\": \"Plan: do it\", \"assign_of\": 20},{\"title\": \"'"$GT"'\", \"body\": \"Plan: do it\"},{\"title\": \"Tag job (assign-of-20)\", \"body\": \"Plan: do it\"},{\"title\": \"P0 job\", \"body\": \"Plan: do it\"}]}' >"$T/out/split-9.out"
sh_ start 'echo "start $*" >>"$RT/log"
p=4${2//[^0-9]/}9; d=$RT/proc/$p; mkdir -p "$d"
printf "$p (a) b) S 1 $p $p 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-worker "$1" route-split-$3 >"$d/cmdline"; echo "$p 777"'
chmod +x "$T"/bin/*
export ROUTE_P0_GRACE_S=0 ROUTE_PROPOSE_ADD_WORKER=off
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
r; rm -rf "$T/proc"/*; r
chk "S1 assign item added with --label assign-of-20" 'grep -q "Assign job.*--label assign-of-20" "$T/board.log"'
chk "S2 assign item has no p0-of label" '! grep "Assign job" "$T/board.log" | grep -q "p0-of"'
chk "S3 untagged item keeps p0-of-9" 'grep -q "P0 job.*--label p0-of-9" "$T/board.log"'
chk "S4 title tag gives assign-of-20 and worker-ok" 'grep -q "Tag job (assign-of-20).*--label assign-of-20 --label worker-ok" "$T/board.log"'
chk "S5 tagged title has no p0-of label or part-of" '! grep "Tag job" "$T/board.log" | grep -Eq "p0-of|part of"'
chk "S7 planner assign line gets assign-of-20 and worker-ok" 'grep -q "Gen job: x (assign-of-20).*--label assign-of-20 --label worker-ok" "$T/board.log"'
chk "S8 planner assign line has no p0-of label" '! grep "Gen job" "$T/board.log" | grep -q "p0-of"'
chk "S6 split rules text says to keep the tag" 'grep -q "keep the tag in its title" "$D/tools/route-start"'

# #3490: under a P0, an assigned W's assign-of-N card still gets fix and wake runs
sh_ start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 route-$2 >"$d/cmdline"; echo "4$2 777"'
sh_ secretary 'cat "$RT/held" 2>/dev/null; exit 0'
chmod +x "$T"/bin/*
rm -f "$STATE_DIR/p0-standby-seen.json" "$T/held"
pr5() { printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"%s"}]' "$1" >"$T/prs/5"; }
c5() { echo "[$P1728,{\"number\":5,\"status\":\"$1\",\"prio\":3,\"pin\":false,\"state\":\"OPEN\",\"labels\":[\"worker-ok\"$2]}]" >"$T/cards.json"; }
red() { # FIX LABELS: route card 5 to claude2 into review on PR u12
  reset; rm -rf "$T/prs"/*; printf '{"card":1728,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  c5 Queued "$2"; r; c5 Now "$2"; rm -rf "$T/proc/45"; pr5 "$1"; r; : >"$T/log"; }
"$D/tools/assign-worker" claude2 20 >/dev/null
red "ci: build" ',"assign-of-20"'; r
chk "F1 P0: red-CI PR of W assign-of-N card gets a fix run" '[[ $LOG == *"start claude2 5 --fix u12"* && $OUT != *"held until P0"* ]]'
red "" ',"assign-of-20"'; echo 5 >"$T/held"; r
chk "F3 P0: step finished on W assign-of-N card: wake run" '[[ $LOG == *"start claude2 5 --wake"* && $OUT != *"held until P0"* ]]'
rm -f "$T/held"; red "ci: build" ',"assign-of-20"'
"$D/tools/assign-worker" --clear claude2 >/dev/null; c5 Now ""; r
chk "F2 unassigned W red-CI PR off the P0: held until P0" '[[ $OUT == *"held until P0 #1728 ends"* && $LOG != *"--fix"* ]]'

echo "passed $P failed $F"; [ "$F" = 0 ]
