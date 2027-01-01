#!/bin/bash
# Offline tests for #1745: a split that made no cards backs off.
# until the newest Plan comment changes or 60 min pass. S= overrides the router.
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
export PAIN_CMD=true  # #4681: split_zero_streak raises pain
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export PLANNER_STATE_DIR=$T/planner  # #3737: no live step feed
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


mk() { echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"; }
plan() { printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4] Plan: %s\n' "$1" >"$T/card.txt"; }
tick() { rm -rf "$T/proc"/*; : >"$T/log"; printf '{"card":9,"when":1000}' >"$STATE_DIR/P0"
  echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
  OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
# a split run is in flight (started by the last tick): end it with JSON list, read it
split_with() {
  rm -rf "$T/proc"/*; : >"$T/log"
  printf '{"result":"```json\\n%s\\n```"}' "$1" >"$T/out/split-9.out"
  OUT=$(python3 -I "$S" 2>&1); : >"$T/log"; OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
mk; plan one
tick
chk "B0 first tick: split starts" '[[ $LOG == *"--split 9"* ]]'
: >"$T/sec.log"; split_with '{\"cards\": []}'
chk "B1 empty split queues one item" '[ "$(grep -c "^add-local.*split found nothing" "$T/sec.log")" = 1 ]'
tick
chk "B2 same Plan comment -> no split" '[[ $LOG != *"--split"* && $OUT == *"found nothing, same Plan comment"* ]]'
tick
chk "B3 still none on the next tick" '[[ $LOG != *"--split"* ]]'
plan two; tick
chk "B4 new Plan comment -> split allowed" '[[ $LOG == *"--split 9"* ]]'
: >"$T/sec.log"; split_with '{\"cards\": []}'
chk "B5 empty again under plan two -> its own item" '[ "$(grep -c "^add-local.*split found nothing" "$T/sec.log")" = 1 ]'
# same Plan comment, 61 min later: allowed, but no second item
sed -i 's/"t": [0-9]*/"t": 1000/' "$STATE_DIR/split-empty.json"; tick
chk "B6 60 min passed -> split allowed" '[[ $LOG == *"--split 9"* ]]'
: >"$T/sec.log"; split_with '{\"cards\": []}'
chk "B7 same Plan comment -> no second item" '! grep -q "split found nothing" "$T/sec.log"'
# every card dropped (duplicate of an open card) counts as nothing
sed -i 's/"t": [0-9]*/"t": 1000/' "$STATE_DIR/split-empty.json"; plan three
echo '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]},{"number":50,"title":"A (part of #9)","status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":[]}]' >"$T/cards.json"
tick; split_with '{\"cards\": [{\"title\": \"A\", \"body\": \"Plan: x\"}]}'
tick
chk "B8 all dropped as duplicates -> backs off" '[[ $LOG != *"--split"* ]]'
# a card made: no back-off
db() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1], isolation_level=None)
for r in c.execute(sys.argv[2]): print(*r)' "$ROUTE_DB" "$1"; }
mk; plan four; rm -f "$STATE_DIR/split-empty.json"; tick
db "UPDATE splits SET k=1 WHERE state='running'"  # full allowance (#3335)
split_with '{\"cards\": [{\"title\": \"Z\", \"body\": \"Plan: x\"}]}'
chk "B9 cards made -> no back-off" '[[ $LOG == *"--split 9"* ]]'
# #2393: three backticks inside a card body do not end the JSON block
mk; plan tick2393; rm -f "$STATE_DIR/split-empty.json"; tick
split_with '{\"cards\": [{\"title\": \"Y\", \"body\": \"Plan: run\\\\n```\\\\nx\\\\n```\"}]}'
chk "B10 backticks in a body -> cards read" '[[ $OUT != *"no usable JSON"* && $OUT == *"split #9"* ]]'
# #1907: the secretary tags its posts "[L4 claude]"
sectag() { printf 'Card #9: t\n\n[body, by u]\nb\n\n[comment by u]\n[L4 claude] Plan: %s\n' "$1" >"$T/card.txt"; }
hash_of() { python3 -I - "$S" <<'PY'
import importlib.machinery as m, importlib.util as u, sys, os
l = m.SourceFileLoader("r", sys.argv[1]); sp = u.spec_from_loader("r", l); r = u.module_from_spec(sp)
sp.loader.exec_module(r)
o = object.__new__(r.Router) if hasattr(r, "Router") else None
print(r.Router.plan_hash(o, 9))
PY
}
mk; sectag one; OUT=$(hash_of)
chk "C1 [L4 claude] Plan comment gives a hash" '[[ $OUT =~ ^[0-9a-f]{12}$ ]]'
H1=$OUT; sectag two; OUT=$(hash_of)
chk "C2 changed secretary Plan -> other hash" '[[ $OUT =~ ^[0-9a-f]{12}$ && $OUT != "$H1" ]]'
sectag one; rm -f "$STATE_DIR/split-empty.json"; tick; : >"$T/sec.log"; split_with '{\"cards\": []}'
sectag two; tick
chk "C3 new secretary Plan ends the backoff" '[[ $LOG == *"--split 9"* ]]'
split_with '{\"cards\": []}'  # end C3's run (it read Plan two)
# no Plan comment: two empty splits one backoff apart queue two items
mk; printf 'Card #9: t\n\n[body, by u]\nb\n' >"$T/card.txt"; rm -f "$STATE_DIR/split-empty.json"; : >"$T/sec.log"
tick; split_with '{\"cards\": []}'
sed -i 's/"t": [0-9]*/"t": 1000/' "$STATE_DIR/split-empty.json"; tick; split_with '{\"cards\": []}'
chk "C4 no Plan: two empty splits queue two items" '[ "$(grep -c "^add-local.*split found nothing" "$T/sec.log")" = 2 ]'
# #1927 (a): a p0-of-N card leaving Queued/Now ends the back-off after the floor
mk; plan five; rm -f "$STATE_DIR/split-empty.json"
P0C='{"number":60,"title":"S","status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["p0-of-9"]}'
echo "[$(cat <<<'{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'),$P0C]" >"$T/cards.json"
tick; split_with '{\"cards\": []}'
chk "D0 empty split stores the p0-of-N set" 'grep -q "\"sig\": \[60\]" "$STATE_DIR/split-empty.json"'
mk; tick
chk "D1 card merged, before the floor -> waits" '[[ $LOG != *"--split"* ]]'
sed -i 's/"t": [0-9]*/"t": '$(( $(date +%s) - 1000 ))'/' "$STATE_DIR/split-empty.json"; tick
chk "D2 card merged, after the floor -> split" '[[ $LOG == *"--split 9"* ]]'
# no change in the set: still waits after the floor
echo "[$(cat <<<'{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'),$P0C]" >"$T/cards.json"
split_with '{\"cards\": []}'; sed -i 's/"t": [0-9]*/"t": '$(( $(date +%s) - 1000 ))'/' "$STATE_DIR/split-empty.json"; tick
chk "D3 same set after the floor -> still waits" '[[ $LOG != *"--split"* ]]'
# #1927 (b): the only standby worker is remote; a free local worker runs the split
# (a stub Router: claude3 remote in p0-standby, claude2 local and free)
mk; plan six; rm -f "$STATE_DIR/split-empty.json"
split_remote() { python3 -I - "$S" "$1" <<'PYEND'
import importlib.machinery as m, importlib.util as u, sys, sqlite3
l = m.SourceFileLoader("r", sys.argv[1]); sp = u.spec_from_loader("r", l); r = u.module_from_spec(sp)
sp.loader.exec_module(r)
o = object.__new__(r.Router)
o.c = sqlite3.connect(":memory:")
o.c.execute("CREATE TABLE splits(id integer primary key, key, card, worker, started, pid, st, k, state)")
o.c.execute("CREATE TABLE routes(card)")
o.split_ended = False; o.freed = set(); o.dry = True
o.workers = ["claude3", "claude2"]; o.host = {"claude3": "vps2"}
o.verdict = {"claude3": {"state": "p0-standby"}, "claude2": {"state": sys.argv[2]}}
o.cap_left = lambda now: 5
r.open_parents = lambda cards: set()
r.limits_or_local_busy = lambda now: ""
cards = [{"number": 9, "state": "OPEN", "status": "Now", "labels": []}]
o.split_start(cards, {"card": 9, "when": 1000}, 2000)
PYEND
}
OUT=$(split_remote idle)
chk "D4 remote standby, free local worker -> split under it" '[[ $OUT == *"split #9: claude2 standby -> split run"* ]]'
OUT=$(split_remote busy)
chk "D5 remote standby, local worker busy -> no split" '[[ $OUT == *"no free local worker"* ]]'
# #2047: no p0-standby worker -> split_start returns before read-card
cnt() { printf '#!/bin/bash\necho x >>"$RT/reads"; cat "$RT/card.txt"\n' >"$T/bin/cbody"; chmod +x "$T/bin/cbody"; }
split_idle() { : >"$T/reads"; ROUTE_CARDBODY_CMD=$T/bin/cbody python3 -I - "$S" "$1" <<'PYEND'
import importlib.machinery as m, importlib.util as u, sys, sqlite3, time
l = m.SourceFileLoader("r", sys.argv[1]); sp = u.spec_from_loader("r", l); r = u.module_from_spec(sp)
sp.loader.exec_module(r)
o = object.__new__(r.Router)
o.c = sqlite3.connect(":memory:")
o.c.execute("CREATE TABLE splits(id integer primary key, key, card, worker, started, pid, st, k, state)")
o.c.execute("CREATE TABLE routes(card)")
o.split_ended = False; o.freed = set(); o.dry = True
o.workers = ["claude2"]; o.host = {}
o.verdict = {"claude2": {"state": sys.argv[2]}}
o.cap_left = lambda now: 5
r.open_parents = lambda cards: set()
r.limits_or_local_busy = lambda now: ""
now = int(time.time())
o.split_mem(9, {"plan": o.plan_hash(9), "t": now, "item": None})
o.card_texts = {}  # #3613: drop the setup read from the per-run cache
open(r.os.environ["RT"] + "/reads", "w").close()
# #4810: a recent P0, so the 30 min starve rule does not fire
o.split_start([{"number": 9, "state": "OPEN", "status": "Now", "labels": []}], {"card": 9, "when": now}, now)
PYEND
}
cnt; plan seven
OUT=$(split_idle busy); R=$(wc -l <"$T/reads")
chk "E1 no standby worker -> zero read-card calls" '[[ $R = 0 && $OUT == *"no worker in p0-standby"* ]]'
OUT=$(split_idle p0-standby); R=$(wc -l <"$T/reads")
chk "E2 standby under back-off -> same wait, one read" '[[ $R = 1 && $OUT == *"found nothing, same Plan comment"* ]]'
# #2489: a failed Plan read holds the back-off at most the floor
mk; plan eight; rm -f "$STATE_DIR/split-empty.json"; tick; split_with '{\"cards\": []}'
printf '#!/bin/bash\nexit 1\n' >"$T/bin/body"
tick
chk "F1 read failed, inside floor -> waits, says so" '[[ $LOG != *"--split"* && $OUT == *"Plan comment read failed"* && $OUT != *"same Plan comment"* ]]'
sed -i 's/"t": [0-9]*/"t": '$(( $(date +%s) - 1000 ))'/' "$STATE_DIR/split-empty.json"; tick
chk "F2 read failed, past the floor -> split" '[[ $LOG == *"--split 9"* ]]'
sh_ body 'cat "$RT/card.txt"'; chmod +x "$T/bin/body"; split_with '{\"cards\": []}'
sed -i 's/"t": [0-9]*/"t": '$(( $(date +%s) - 1000 ))'/' "$STATE_DIR/split-empty.json"; tick
chk "F3 good read, same Plan, past the floor -> still waits" '[[ $LOG != *"--split"* && $OUT == *"same Plan comment"* ]]'
# #2497: the run read Plan A; Plan B posted while it ran; it ends empty
mk; plan alpha; rm -f "$STATE_DIR/split-empty.json"; tick
plan beta; : >"$T/sec.log"; split_with '{\"cards\": []}'
# (split_with: tick 1 ends the run, tick 2 is the next split check)
chk "G2 Plan B is new to the back-off -> split runs" '[[ $LOG == *"--split 9"* ]]'
HA=$(plan alpha; hash_of); plan beta
chk "G1 empty end saves the Plan the run read (A)" 'grep -q "$HA" "$STATE_DIR/split-empty.json"'
# #3335 (card NH of #1728): a split that filed cards marks its Plan
mk; plan five; rm -f "$STATE_DIR/split-empty.json"; tick
db "UPDATE splits SET k=3 WHERE state='running'"; : >"$T/sec.log"
split_with '{\"cards\": [{\"title\": \"Q\", \"body\": \"Plan: x\"}]}'
tick
chk "M1 filed 1 of 3, same Plan -> no split, no p0 item" '[[ $LOG != *"--split"* ]] && ! grep -q "split found nothing" "$T/sec.log"'
plan six; tick
chk "M2 new Plan comment -> split starts" '[[ $LOG == *"--split 9"* ]]'
db "UPDATE splits SET state='done' WHERE state='running'"
mk; plan seven; rm -f "$STATE_DIR/split-empty.json"; tick
db "UPDATE splits SET k=1 WHERE state='running'"
split_with '{\"cards\": [{\"title\": \"R\", \"body\": \"Plan: x\"}]}'
chk "M3 filed the full allowance -> next tick may split" '[[ $LOG == *"--split 9"* ]]'
# #2679: a running row whose start never got a pid is retried, not read as empty
mk; plan pid0; rm -f "$STATE_DIR/split-empty.json"; echo '{"keep": 1}' >"$STATE_DIR/split-empty.json"
printf '{"result":"```json\\n{\\"cards\\": []}\\n```"}' >"$T/out/split-9.out"
db "UPDATE splits SET state='done' WHERE state='running'"
db "INSERT INTO splits(key, card, worker, started, pid, st, k, state, plan) VALUES('9 1000', 9, 'claude3', 1, 0, 0, 1, 'running', 'x')"
ID=$(db "SELECT max(id) FROM splits"); : >"$T/sec.log"; tick
chk "H1 pid-0 row -> failed, says retry" '[[ $(db "SELECT state FROM splits WHERE id=$ID") = failed && $OUT == *"start never got a pid; retry"* ]]'
chk "H2 pid-0 row -> split-empty.json unchanged" '[ "$(cat "$STATE_DIR/split-empty.json")" = "{\"keep\": 1}" ] && ! grep -q "split found nothing" "$T/sec.log"'
chk "H3 same run starts a new split for the Plan" '[[ $LOG == *"--split 9"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
