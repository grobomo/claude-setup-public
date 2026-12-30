#!/bin/bash
# Offline tests for #3655 (decision 0253): a worker in p0-standby for
# P0_BORROW_AFTER_MIN min with no startable P0 card may start a normal card. S=path overrides the router (mutations).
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
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS="claude2 claude3"
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
for w in claude2 claude3; do printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w"; done >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"


N5='{"number":5,"status":"Queued","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}'
P9='{"number":9,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok","p0-of-1728"]}'
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
# setup MIN_AGO [EXTRA_CARD_JSON]: P0 #1728 pending, claude2 first seen in p0-standby MIN_AGO min ago
setup() {
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$STATE_DIR"/{P0,ASSIGN,p0-borrow.json}; : >"$T/log"
  unset P0_BORROW_AFTER_MIN ROUTE_P0_BORROW
  printf '{"card":1728,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  printf '{"claude2":%s,"claude3":%s}' "$(( $(date +%s) - $1 * 60 ))" "$(date +%s)" >"$STATE_DIR/p0-standby-seen.json"
  printf '[%s%s]' "$N5" "${2:+,$2}" >"$T/cards.json"
}
setup 16
r
chk "B1 16 min in standby, no P0 card -> claude2 borrows #5" '[[ $LOG == *"start claude2 5"* && $OUT == *"borrowed #5"* ]]'
chk "B1 borrow recorded" 'grep -q "\"claude2\": 5" "$STATE_DIR/p0-borrow.json"'
: >"$T/log"; r
chk "B2 next tick: p0_pass keeps the borrowed run" '[[ $LOG != *stop* && -d $T/proc/45 && $OUT != *"p0 -> save, stop"* ]]'
setup 7
r
chk "B3 7 min (default 8) -> no borrow" '[[ $LOG != *start* ]]'
setup 8
r
chk "B10 8 min (default 8, #3851) -> claude2 borrows #5" '[[ $LOG == *"start claude2 5"* ]]'
setup 16 "$P9"
r
chk "B4 startable P0 card -> claude2 gets the P0 card" '[[ $LOG == *"start claude2 9"* && $LOG != *"start claude2 5"* ]]'
setup 16
r; rm -f "$STATE_DIR/p0-standby-seen.json"; printf '[%s,%s]' "$N5" "$P9" >"$T/cards.json"; : >"$T/log"
printf '{"claude3":%s}' "$(date +%s)" >"$STATE_DIR/p0-standby-seen.json"
r
chk "B5 borrowed run kept when a P0 card turns startable; a free worker gets it" '[[ -d $T/proc/45 && $LOG == *"start claude3 9"* && $LOG != *"start claude2"* && $OUT != *"p0 -> save, stop"* ]]'
setup 16; export ROUTE_P0_BORROW=off
r
chk "B6 ROUTE_P0_BORROW=off -> no borrow" '[[ $LOG != *start* ]]'
setup 6; export P0_BORROW_AFTER_MIN=5
r
chk "B7 P0_BORROW_AFTER_MIN=5, 6 min -> borrow" '[[ $LOG == *"start claude2 5"* ]]'
setup 16; mkdir -p "$STATE_DIR/ASSIGN"; echo 7 >"$STATE_DIR/ASSIGN/claude2"
r
chk "B8 assigned worker does not borrow another card" '[[ $LOG != *"start claude2 5"* ]]'
setup 16; mkdir -p "$STATE_DIR/ASSIGN"; echo 5 >"$STATE_DIR/ASSIGN/claude3"
r
chk "B9 a card pinned for another worker is not borrowed" '[[ $LOG != *"start claude2 5"* ]]'
rm -rf "$STATE_DIR/ASSIGN"
echo "passed $P failed $F"; [ "$F" = 0 ]
