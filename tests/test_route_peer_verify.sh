#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline tests for #4637 (part of #1728): under P0 a worker in p0-standby
# starts one route-start --peer-verify run when the Verify backlog is not
# empty. S=path overrides the router (mutations).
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
sh_ start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4900; mkdir -p "$d"
printf "4900 (a) b) S 1 4900 4900 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 route-peer-verify >"$d/cmdline"; echo "4900 777"'
sh_ count 'cat "$RT/backlog"'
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
export ROUTE_PEER_VERIFY_CMD=$T/bin/count ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

# card 5 (not P0) in review with a PR; optional extra card 9 = the P0 (Queued)
cards() { printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}%s]' "$1" "$2" >"$T/cards.json"; }
P0C=',{"number":9,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }

cards() { printf '[{"number":5,"status":"Now","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"; }
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
setup() {  # BACKLOG_TEXT
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$STATE_DIR/P0"; : >"$T/log"
  echo "$1" >"$T/backlog"; cards
  printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  r
}
db() { python3 -I -c "import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone()[0])" "$T/routes.db" "$1"; }

setup "VERIFY-BACKLOG 3"
chk "V1 p0-standby + backlog 3 -> peer-verify run" '[[ $LOG == *"start claude2 --peer-verify"* && $(db "select count(*) from peer_verifies where state=\"running\"") = 1 ]]'
r
chk "V2 next tick: one running run, no second start" '[[ $(grep -c -e --peer-verify <<<"$LOG") = 1 ]]'
setup "VERIFY-BACKLOG 0"
chk "V3 backlog 0 -> no run" '[[ $LOG != *--peer-verify* ]]'
setup "garbage"
chk "V4 picker prints junk -> no run" '[[ $LOG != *--peer-verify* ]]'
ROUTE_PEER_VERIFY=off setup "VERIFY-BACKLOG 3"
chk "V5 ROUTE_PEER_VERIFY=off -> no run" '[[ $LOG != *--peer-verify* ]]'
rm -rf "$T/proc"/*; setup "VERIFY-BACKLOG 3"; rm -rf "$T/proc"/*; r
chk "V6 run ended: row done, gap holds the next start" '[[ $(db "select state from peer_verifies order by id desc limit 1") = done && $(grep -c -e --peer-verify <<<"$LOG") = 1 ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
