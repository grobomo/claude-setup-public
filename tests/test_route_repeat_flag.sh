#!/bin/bash
# Offline tests for #2179: the same worker FLAG twice, with no manager
# answer between, stops the hand-out (label manager) and raises ONE
# secretary item. S=path overrides the router (mutation runs).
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


cards() { printf '[{"number":5,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"; }
flag() { printf '{"t":%s,"card":5,"worker":"%s","pr":"","kind":"flag","text":"%s"}\n' "$1" "${3:-claude2}" "$2" >>"$T/flags.jsonl"; }
answer() { printf '{"t":%s,"card":5,"kind":"answer","text":"answered"}\n' "$1" >>"$T/flags.jsonl"; }
r() { OUT=$(python3 -I "$S" 2>&1); }
items() { grep -c "^sec add-local alert #5 flagged" "$T/log"; }
setup() { rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$T/flags.jsonl" "$STATE_DIR"/flag-repeat; : >"$T/log"; cards; }
CD="FLAG: can't do: re-scope first"

setup; flag 100 "$CD"; r
chk "R1 one flag -> card is handed out" 'grep -q "gets #5" <<<"$OUT" && ! grep -q "act unlabel 5" "$T/log"'
setup; flag 100 "$CD"; flag 200 "$CD" claude6; r
chk "R2 second same flag -> not handed out, unlabel" '! grep -q "gets #5" <<<"$OUT" && grep -q "act unlabel 5" "$T/log"'
r; r
chk "R3 third hand-out try, two more ticks: still none, ONE item" '! grep -q "gets #5" <<<"$OUT" && [ "$(items)" = 1 ]'
setup; flag 100 "$CD"; flag 200 "FLAG: can't do: other thing"; r
chk "R4 different text -> handed out" 'grep -q "gets #5" <<<"$OUT"'
setup; flag 100 "$CD"; flag 200 "$CD"; answer 300; r
chk "R5 answer after the flags -> handed out" 'grep -q "gets #5" <<<"$OUT"'
setup; flag 100 "$CD"; answer 150; flag 200 "$CD"; r
chk "R6 answer between them -> one flag since, handed out" 'grep -q "gets #5" <<<"$OUT"'
setup; flag 100 "FLAG: needs a decision"; flag 200 "FLAG: needs a decision"; r
chk "R7 not a can't-do flag -> handed out" 'grep -q "gets #5" <<<"$OUT"'
echo "passed $P failed $F"; [ "$F" = 0 ]
