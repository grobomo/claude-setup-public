#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
. "$(dirname "$0")/lib/route-standing-fake.sh"
# Offline tests for #3580 (plan 3498 Part C): a worker assigned to N whose
# tick rows said "assigned" for ASSIGN_STEP_AFTER_MIN gets one assign-step run on
# N, also during a P0; a run that ended with no PR and no ASSIGN-STEP line
# holds the next one for ASSIGN_STEP_RETRY_MIN. Plus the route-start prompt.
# S=path overrides the router, RS= route-start (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
RS=${RS:-"$D/tools/route-start"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: ${OUT: -1500}"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state/ASSIGN" "$T/out"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'if [ "$1" = --open ]; then echo "[]"; exit; fi
cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
# fake start: a live process 4N with start time 777
sh_ start 'echo "start $*" >>"$RT/log"; n=${!#}; d=$RT/proc/4$n; mkdir -p "$d"
printf "4$n (a) b) S 1 4$n 4$n 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
echo "4$n 777"'
sh_ stop 'echo "stop $*" >>"$RT/log"; rm -rf "$RT/proc/$3"'
for c in act secretary unblock; do sh_ $c 'echo "act $*" >>"$RT/log"'; done
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
# #4168: fake gh pr view N: $RT/view/N = last commit time, "new" or "old"
sh_ prview 'n=$1; v=$(cat "$RT/view/$n" 2>/dev/null)
[ "$v" = new ] && d=$(date -u -d "+1 hour" +%Y-%m-%dT%H:%M:%SZ) || d=2020-01-01T00:00:00Z
echo "{\"url\":\"u\",\"state\":\"OPEN\",\"mergedAt\":null,\"commits\":[{\"committedDate\":\"$d\",\"parents\":[1],\"messageHeadline\":\"x\"}]}"'
chmod +x "$T"/bin/*
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/board.env"; mkdir -p "$T/view"
export BOARD_CONFIG=$T/board.env ROUTE_PRVIEW_CMD=$T/bin/prview
export ROUTE_UNBLOCK_CMD=$T/bin/unblock XDG_STATE_HOME=$T/xdg
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off ROUTE_P0_SPLIT=off
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export EXAM=$T/exam ROUTE_P0_GRACE_S=0; mkdir -p "$EXAM/results"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
route_standing_fake "$T"  # #4277: never the real file-standing-card
export ASSIGN_STEP_AFTER_MIN=10 ASSIGN_STEP_RETRY_MIN=60
TK=$STATE_DIR/router-worker-ticks.jsonl
echo 20 >"$STATE_DIR/ASSIGN/claude2"

r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
reset() { rm -rf "$T/routes.db" "$T/proc"/* "$T/out"/* "$STATE_DIR/P0"; : >"$T/log"; }
# ticks M: claude2 "assigned to #20" rows from M min ago to 1 min ago
ticks() { now=$(date +%s); : >"$TK"; for a in "$1" 1; do
  printf '{"t":%s,"w":"claude2","state":"assigned","why":"assigned to #20"}\n' $((now - a*60)) >>"$TK"; done; }
db() { python3 -I -c 'import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone())' "$T/routes.db" "$1"; }
q='"prio":0,"pin":false,"state":"OPEN"'
C20="{\"number\":20,\"status\":\"Now\",$q,\"labels\":[\"worker-ok\"]}"
P0C="{\"number\":1728,\"status\":\"Now\",$q,\"labels\":[\"worker-ok\"]},{\"number\":21,\"status\":\"Queued\",$q,\"labels\":[\"worker-ok\",\"p0-of-1728\"]}"
p0() { printf '{"card":1728,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"; }

# N in Now (no startable assign card), no P0
echo "[$C20]" >"$T/cards.json"
reset; ticks 9; r
chk "A1 9 min assigned: no assign-step" '[[ $LOG != *"--assign-step"* ]] && [[ $OUT == *"assigned 9 min, assign-step after 10"* ]]'
reset; ticks 11; r
chk "A2 11 min assigned: one assign-step run on N" '[ "$(grep -c "start claude2 --assign-step 20" "$T/log")" = 1 ]'
r
chk "A3 next tick: the run is alive, no second start" '[ "$(grep -c -- "--assign-step" "$T/log")" = 1 ] && [[ $OUT == *"assign-step #20 claude2: running"* ]]'

# #3618: lock-held error rows (log_skip, #1668) do not break the run
row() { printf '{"t":%s,"w":"claude2","state":"%s","why":"%s"}\n' $((now - $1*60)) "$2" "$3" >>"$TK"; }
lk() { now=$(date +%s); : >"$TK"; for a in 11 9 7 5 3 1; do
  row "$a" assigned "assigned to #20"; [ "$a" = 1 ] || row $((a-1)) error lock-held; done; }
reset; lk; r
chk "L1 lock-held rows between assigned rows: one assign-step" '[ "$(grep -c "start claude2 --assign-step 20" "$T/log")" = 1 ]'
reset; ticks 11; row 0 error lock-held; r
chk "L2 newest row lock-held after 11 min assigned: one assign-step" '[ "$(grep -c "start claude2 --assign-step 20" "$T/log")" = 1 ]'
reset; now=$(date +%s); : >"$TK"; for a in 11 9 7 5; do row "$a" assigned "assigned to #20"; done; row 3 busy x; row 1 assigned "assigned to #20"; r
chk "L3 a busy row 3 min ago breaks the run: no assign-step" '[[ $LOG != *"--assign-step"* ]]'

# P0 active (a startable p0 card claude2 may not take)
echo "[$C20,$P0C]" >"$T/cards.json"
reset; p0; ticks 11; r
chk "P1 P0 active: assign-step starts (p0_held lets it through)" '[[ $LOG == *"start claude2 --assign-step 20"* ]]'
r
chk "P2 P0 pass keeps the assign-step run" '[[ $LOG != *"stop claude2 assign-step-20"* ]] && [ "$(db "SELECT state FROM assign_steps")" = "('"'"'running'"'"',)" ]'
rm -f "$STATE_DIR/ASSIGN/claude2"; r; echo 20 >"$STATE_DIR/ASSIGN/claude2"
chk "P3 unassigned during the P0: the P0 pass stops it" '[[ $LOG == *"stop claude2 assign-step-20"* ]]'

# Loop guard: the run ends with no PR and no line -> stuck, 60 min wait
echo "[$C20]" >"$T/cards.json"
reset; ticks 11; r; rm -rf "$T/proc"/*; echo "did nothing" >"$T/out/assign-step-20.out"
r
chk "R1 ended with no PR, no line: stuck" '[ "$(db "SELECT state FROM assign_steps")" = "('"'"'stuck'"'"',)" ]'
ticks 11; r
chk "R2 no new assign-step within ASSIGN_STEP_RETRY_MIN" '[ "$(grep -c -- "--assign-step" "$T/log")" = 1 ] && [[ $OUT == *"last one ended stuck"* ]]'
ASSIGN_STEP_RETRY_MIN=0 r
chk "R3 after the wait: a new assign-step" '[ "$(grep -c -- "--assign-step" "$T/log")" = 2 ]'
reset; ticks 11; r; rm -rf "$T/proc"/*
echo "ASSIGN-STEP: all steps wait on the user or a review" >"$T/out/assign-step-20.out"; r
chk "R4 the line: waiting" '[ "$(db "SELECT state FROM assign_steps")" = "('"'"'waiting'"'"',)" ]'
reset; ticks 11; r; rm -rf "$T/proc"/*
printf '[{"number":9,"state":"OPEN","url":"u/pull/9","head":"h"}]' >"$T/prs/20"; echo new >"$T/view/9"; r; rm -f "$T/prs/20"
chk "R5 a PR pushed during the run: done, and a new assign-step may start" '[ "$(db "SELECT state FROM assign_steps WHERE id=1")" = "('"'"'done'"'"',)" ]'
# #4168: an open PR whose head predates the run is not new work
reset; ticks 11; r; rm -rf "$T/proc"/*
printf '[{"number":9,"state":"OPEN","url":"u/pull/9","head":"h"}]' >"$T/prs/20"; echo old >"$T/view/9"; r; rm -f "$T/prs/20"
chk "R5b old open PR, no push in the run: stuck, not done" '[ "$(db "SELECT state FROM assign_steps WHERE id=1")" = "('"'"'stuck'"'"',)" ]'
# #4141: a 'stopped' row (router stop) does not hold the next try
reset; ticks 11; r; rm -rf "$T/proc"/*; : >"$T/log"
python3 -I -c 'import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute("UPDATE assign_steps SET state=\"stopped\", ended=?",(int(sys.argv[2]),));c.commit()' "$T/routes.db" "$(date +%s)"
ticks 11; r
chk "R6 after a stopped row: a new assign-step starts" '[ "$(grep -c -- "--assign-step" "$T/log")" = 1 ]'

# #4526: after a step ended 'done' the next one starts on the next tick
# (no idle ASSIGN_STEP_AFTER_MIN); after 'waiting' it holds; a fresh
# assignment still waits.
endstep() { # $1: done | waiting | stuck
  reset; ticks 11; r; rm -rf "$T/proc"/*
  case $1 in
    done) printf '[{"number":9,"state":"OPEN","url":"u/pull/9","head":"h"}]' >"$T/prs/20"; echo new >"$T/view/9" ;;
    waiting) echo "ASSIGN-STEP: all steps wait on the user or a review" >"$T/out/assign-step-20.out" ;;
    stuck) echo "did nothing" >"$T/out/assign-step-20.out" ;;
  esac
  ROUTE_ASSIGN_STEP=off r; rm -f "$T/prs/20"; rm -rf "$T/proc"/*; : >"$T/log"; }
endstep "done"; ticks 2; r
chk "C1 after done, 2 min assigned: next step starts, reason logged" '[ "$(grep -c -- "--assign-step" "$T/log")" = 1 ] && [[ $OUT == *"chain after done"* ]]'
endstep waiting; ticks 2; r
chk "C2 after waiting: no step (holds)" '[[ $LOG != *"--assign-step"* ]]'
endstep stuck; ticks 11; r
chk "C3 after stuck, 11 min: still held 60 min" '[[ $LOG != *"--assign-step"* ]] && [[ $OUT == *"last one ended stuck"* ]]'
reset; ticks 2; r
chk "C4 fresh assignment, 2 min: waits" '[[ $LOG != *"--assign-step"* ]]'
endstep "done"; ticks 2; ASSIGN_STEP_CHAIN_MIN=0 r
chk "C5 done older than CHAIN_MIN: waits again" '[[ $LOG != *"--assign-step"* ]]'

# #3639: the assigned worker on a remote host (roster). Fake ssh =
# worker-ctl with its state in remote.json; rstart = route-start
# (ROUTE_PROMPT_ONLY=1: a prompt, as the remote path asks).
cat >"$T/bin/fakessh" <<'EOF'
#!/usr/bin/python3 -I
import json, os, sys
rt = os.environ["RT"]; t = sys.argv[-1].split()
open(rt + "/ssh.log", "a").write(sys.argv[-2] + " " + sys.argv[-1] + "\n")
p = rt + "/remote.json"
st = json.load(open(p)) if os.path.exists(p) else {}
if t[0] == "start":
    open(rt + "/rprompt", "w").write(sys.stdin.read())
    st.setdefault(t[1], {})[t[2]] = {"pid": 5000 + int(t[2]), "start": 111,
                                     "state": "running", "out": "did nothing"}
    json.dump(st, open(p, "w")); print(5000 + int(t[2]), 111)
elif t[0] == "status":
    print(json.dumps({"user": "claude2", "routes": [
        {"card": int(c), "pid": r["pid"], "start": r["start"], "state": r["state"]}
        for c, r in st.get("claude2", {}).items()]}))
elif t[0] == "result":
    r = st.get(t[1], {}).get(t[2], {})
    print(json.dumps({"card": int(t[2]), "state": r.get("state", "none"),
                      "rc": 0, "out": r.get("out", ""), "err_tail": ""}))
EOF
sh_ rstart 'echo "start $* only=$ROUTE_PROMPT_ONLY" >>"$RT/log"
echo "ASSIGN PROMPT $*"'
chmod +x "$T/bin/fakessh" "$T/bin/rstart"
rr() { OUT=$(ROUTE_START_CMD=$T/bin/rstart ROUTE_REMOTE=1 ROUTE_ROSTER=$T/roster \
  ROUTE_SSH=$T/bin/fakessh ROUTE_SSH_TIMEOUT=5 python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
printf 'vps2 claude2 1\n' >"$T/roster"
echo "[$C20]" >"$T/cards.json"
reset; rm -f "$T/remote.json" "$T/ssh.log"; ticks 11; rr
chk "M1 remote assigned 11 min: one start on its host with --assign-step 20" '[ "$(grep -c "start claude2 --assign-step 20 only=1" "$T/log")" = 1 ] && [ "$(grep -Ec "@vps2 start claude2 20( |$)" "$T/ssh.log")" = 1 ] && grep -q "ASSIGN PROMPT claude2 --assign-step 20" "$T/rprompt"'
chk "M2 the row has the remote pid" '[ "$(db "SELECT state, pid FROM assign_steps")" = "('"'"'running'"'"', 5020)" ]'
rr
chk "M3 next tick: running on vps2, no second start" '[ "$(grep -c "start claude2 20" "$T/ssh.log")" = 1 ] && [[ $OUT == *"assign-step #20 claude2: running on vps2"* ]]'
python3 -I -c 'import json,sys;p=sys.argv[1];j=json.load(open(p));j["claude2"]["20"]["state"]="done";json.dump(j,open(p,"w"))' "$T/remote.json"
rr
chk "M4 remote run ended: an end state stored, not running" '[ "$(db "SELECT state FROM assign_steps")" = "('"'"'stuck'"'"',)" ] && [[ $OUT != *"assign-step #20 claude2: running"* ]] && grep -q "did nothing" "$T/out/assign-step-20.out"'
reset; rm -f "$T/remote.json" "$T/ssh.log"; ticks 11; mkdir -p "$STATE_DIR/STOP-ONE"; : >"$STATE_DIR/STOP-ONE/claude2"; rr
rm -f "$STATE_DIR/STOP-ONE/claude2"
chk "M5 remote worker stopped: no start call" '! grep -q "start claude2" "$T/ssh.log" 2>/dev/null && [[ $LOG != *"--assign-step"* ]]'
rm -f "$T/roster"

# route-start --assign-step: the prompt lists the files of open assign PRs
cat >"$T/bin/gh" <<G
#!/bin/bash
case "\$1 \$2" in
  "api user") echo owner ;;
  "issue view") echo '{"state":"OPEN","title":"t","body":"b","comments":[]}' ;;
  "issue list") echo '[{"number":30,"title":"assign sub"}]' ;;
  "pr list") echo '[{"number":5,"title":"#30 x","headRefName":"claude2/30-x"},{"number":6,"title":"#20 y (part of #20)","headRefName":"claude2/20-y"}]' ;;
  "pr diff") [ "\$3" = 5 ] && echo tools/a-file; [ "\$3" = 6 ] && echo tools/b-file; true ;;
  *) exit 1 ;;
esac
G
printf '#!/bin/bash\necho "$*" >>"%s/launch.log"\n' "$T" >"$T/bin/aw"
chmod +x "$T/bin/gh" "$T/bin/aw"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/board.env"
OUT=$(env -u ROUTE_PROC GH="$T/bin/gh" BOARD_CONFIG="$T/board.env" BOARD_CMD="" AS_WORKER="$T/bin/aw" ROUTE_SCOPE='' \
  ROUTE_OWNER=owner python3 -I "$RS" claude2 --assign-step 20 2>&1); rc=$?
PF=$T/out/assign-step-20.prompt
chk "S1 route-start --assign-step launches key assign-step-20" '[ $rc = 0 ] && grep -q route-assign-step-20 "$T/launch.log"'
chk "S2 prompt lists the assign-of-N PR files" 'grep -q "#30 assign sub -- tools/a-file" "$PF" && grep -q "PR 6 .* -- tools/b-file" "$PF"'
chk "S3 prompt names the end line" 'grep -q "ASSIGN-STEP: all steps wait on the user or a review" "$PF"'

echo "passed $P failed $F"; [ "$F" = 0 ]
