#!/bin/bash
# Offline tests for #3747 (decision 0259): an unassigned p0-standby worker
# takes a spare assign-of-N card when the assigned worker is busy. S=path overrides the router (mutations).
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
export ROUTE_WORKER_TICKS=$T/ticks.jsonl RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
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
setup 0 "$(c 101 3 "$ASG")" "$(c 102 3 "$ASG")" "$(c 103 3 "$ASG")"
r
chk "O0 w6 busy on #100" '[[ -d $T/proc/4100 ]]'
chk "O1 w5 starts one spare assign-of-100 card" '[[ $OUT == *"w5: overflow #101 (assign-of-100; assigned worker busy)"* && $(n_starts w5) == 1 ]]'
chk "O1 ASSIGN_OVERFLOW_KEEP (1) card stays Queued for w6" '[[ $(cat "$T/log" | grep -c "^start w[345] 10[123]") == 2 ]]'
setup 0 "$(c 101 3 "$ASG")" "$(c 102 3 "$ASG")" "$(c 103 3 "$ASG")"; export ASSIGN_OVERFLOW_KEEP=3
r
chk "O2 ASSIGN_OVERFLOW_KEEP=3 -> no overflow" '[[ $LOG != *"start w5"* ]]'
setup 0 "$(c 101 3 "$ASG")"
r
chk "O3 one assign card -> w5 none" '[[ $LOG != *"start w5"* ]]'
chk "O3 idle reason names #101 assigned to w6" '[[ $OUT == *"#101 assigned to w6"* ]]'
setup 0 "$(c 101 3 '"worker-ok","assign-of-100","blocked"')" "$(c 102 3 '"worker-ok","assign-of-100","manager"')" "$(c 103 3 '"worker-ok","assign-of-100","this-host"')" "$(c 104 3 '"worker-ok","assign-of-100","this-host"')" "$(c 105 3 '"worker-ok","assign-of-100","this-host"')"
r
chk "O4 blocked, manager, this-host never overflow" '[[ $LOG != *"start w5"* && $LOG != *"start w4"* && $LOG != *"start w3"* ]]'
F8='"worker-ok"'
setup 16 "$(c 5 3 '"x"')" "$(c 6 3 '"worker-ok","blocked"')" "$(c 7 3 '"worker-ok","manager"')" "$(c 8 3 "$F8")"
echo '{"card":8,"kind":"flag","t":1}' >"$ROUTE_FLAGS"
r
chk "O5 blocked, manager, flagged -> no borrow" '[[ $LOG != *"start w5 "[678]* ]]'
chk "O5 card #5 without worker-ok is not borrowed (#4453)" '[[ $LOG != *"start w5 5"* ]]'
setup 16 "$(c 8 3 "$F8")"
echo '{"card":8,"kind":"flag","t":1}' >"$ROUTE_FLAGS"
r
chk "O5 flagged card only -> no borrow" '[[ $LOG != *"start w5"* ]]'
chk "O5 no borrow: why letter G, not M (#4453)" 'grep "\"w5\"" "$ROUTE_WORKER_TICKS" | tail -1 | grep -q "G:1"'
setup 16 "$(c 8 3 "$F8")" "$(c 9 3 '"worker-ok"')"
echo '{"card":8,"kind":"flag","t":1}' >"$ROUTE_FLAGS"
r
chk "O5 the worker-ok card #9 is not borrowed (#4453)" '[[ $LOG != *"start w5 9"* ]]'
P20='"worker-ok","p0-of-1728"'
setup 16 "$(c 9 0 '"worker-ok"')" "$(c 101 3 "$ASG")" "$(c 102 3 "$ASG")" "$(c 20 3 "$P20")"
r
chk "O6 P0 card first" '[[ $LOG == *"start w5 20"* ]]'
setup 16 "$(c 9 0 '"worker-ok"')" "$(c 101 3 "$ASG")" "$(c 102 3 "$ASG")"
r
chk "O6 then the overflow assign card before a borrow" '[[ $LOG == *"start w5 101"* ]]'
: >"$T/log"; r
chk "O7 next tick keeps the overflow run" '[[ -d $T/proc/4101 && $OUT != *"p0 -> save, stop"* ]]'
rm -rf "$STATE_DIR/ASSIGN"
echo "passed $P failed $F"; [ "$F" = 0 ]
