#!/bin/bash
# Offline tests for #2016: under P0 a card held by an unanswered worker
# FLAG raises one secretary p0 item per flag. S=path overrides the router.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state" "$T/out" "$T/exam/results"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'echo "[]"'
sh_ start 'd=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 route-$2 >"$d/cmdline"; echo "4$2 777"'
sh_ stop 'rm -rf "$RT/proc/$3"'
sh_ act 'echo "act $*" >>"$RT/log"'
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
sh_ secretary 'echo "sec $*" >>"$RT/log"'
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
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off STARVE_MIN=0
export EXAM=$T/exam ROUTE_FLAGS=$T/flags.jsonl
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

# P0 card 9; card 5 is a held sub-card; $1 = labels of card 5
cards() { printf '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]},{"number":5,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":[%s]}]' "$1" >"$T/cards.json"; }
flag() { printf '{"t":%s,"card":5,"worker":"claude2","pr":"","kind":"%s","text":"x"}\n' "$1" "$2" >>"$T/flags.jsonl"; }
r() { OUT=$(python3 -I "$S" 2>&1); }
cnt() { grep -c "^sec .*#5 held by a worker FLAG" "$T/log"; }
setup() {  # $1 = labels of card 5; P0 file; one tick to settle workers
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$T/flags.jsonl" "$STATE_DIR"/P0*; : >"$T/log"
  cards '"worker-ok","p0-of-9","manager"'; r
  rm -rf "$T/proc"/*
  printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  cards "$1"
}
L='"p0-of-9","manager"'

setup "$L"; flag 1766000000 flag; r; r
chk "H1 held card -> one item over two ticks" '[ "$(cnt)" = 1 ] && grep -q "answer with tools/answer-flag 5 TEXT" "$T/log"'
chk "H2 line printed each tick" 'grep -q "^#5 held by a worker FLAG under #9" <<<"$OUT"'
flag 1766000999 flag; r; r
chk "H3 new flag row (new t) -> second item" '[ "$(cnt)" = 2 ]'
setup "$L"; flag 1766000000 "done"; r
chk "H4 kind done -> none" '[ "$(cnt)" = 0 ] && ! grep -q "^#5 held" <<<"$OUT"'
setup '"p0-of-9","blocked"'; flag 1766000000 flag; r
chk "H5 no manager label -> none" '[ "$(cnt)" = 0 ]'
setup "$L"; flag 1766000000 flag; printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
printf 's\t1\tclaude2\n' >/dev/null
# no worker in p0-standby: a startable p0 card keeps the worker busy
cards '"p0-of-9","manager"'
python3 -I - "$T/cards.json" <<'PY'
import json,sys
c=json.load(open(sys.argv[1]))
c.append({"number":6,"status":"Queued","prio":1,"pin":False,"state":"OPEN","labels":["worker-ok","p0-of-9"]})
json.dump(c,open(sys.argv[1],"w"))
PY
r
chk "H6 worker not in p0-standby -> none" '[ "$(cnt)" = 0 ]'
# #2035: status other than Queued/Now is not held by a flag
setup "$L"; flag 1766000000 flag
# card 7 (Queued, manager, no flag) keeps P0 open, so the card 5 status is what decides
sed -i 's/"number":5,"status":"Queued"/"number":5,"status":"Verify"/;s/}]$/},{"number":7,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":["p0-of-9","manager"]}]/' "$T/cards.json"; r
chk "H7 Verify card with newest flag row -> no item, no line" '[ "$(cnt)" = 0 ] && ! grep -q "^#5 held" <<<"$OUT"'
sed -i 's/"number":5,"status":"Verify"/"number":5,"status":"Queued"/' "$T/cards.json"; r
chk "H8 same card back in Queued -> raised" '[ "$(cnt)" = 1 ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
