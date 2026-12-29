#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #3937: a route-act call that times out in the check pass skips that
# route only: one line names the card, the other route is still served.
# S=path overrides the script (mutation checks).
export ROUTE_NO_SYSTEMD_RUN=1
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/proc" "$T/state" "$T/prs" "$T/out"
cat >"$T/bin/act" <<'X'
#!/bin/bash
echo "act $*" >>"$RT/log"
[ "$1 $2" = "status 5" ] && sleep 4
exit 0
X
printf '#!/bin/bash\necho "[]"\n' >"$T/bin/prs"
printf '#!/bin/bash\ncat "$RT/cards.json"\n' >"$T/bin/cards"
printf '#!/bin/bash\nmkdir -p "$RT/proc/4$2"; printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\\n" >"$RT/proc/4$2/stat"; printf "x\\0as-$1\\0route-$2\\0" >"$RT/proc/4$2/cmdline"; echo "4$2 777"\n' >"$T/bin/start"
printf '#!/bin/bash\nexit 0\n' >"$T/bin/nofile"
chmod +x "$T"/bin/*
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.0 1.0 1/200 999" >"$T/loadavg"
: >"$T/log"; : >"$T/limits.csv"
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_ACT_CMD=$T/bin/act
export ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS="claude2 claude3"
export ROUTE_OUT=$T/out ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
export ROUTE_STANDING_CMD=$T/bin/nofile ROUTE_PLANNER_CMD=$T/bin/nofile
export ROUTE_EXAM_AUTO=off ROUTE_PROPOSE_ADD_WORKER=off ROUTE_P0_SPLIT=off
export ROUTE_SPLIT_KICK=off ROUTE_SECRETARY_CMD=$T/bin/nofile
export ROUTE_BOARD_CMD=$T/bin/nofile ROUTE_PR_FILES_CMD="echo []"
export ROUTE_UNBLOCK=off ROUTE_UNBLOCK_CMD=$T/bin/nofile
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do printf "s\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n" "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_HINT_CMD="$T/bin/nofile --hint" ROUTE_BROWSER_CMD="$T/bin/nofile --browser" ROUTE_FILES_CMD="$T/bin/nofile --files"
export PATH=$T/bin:$PATH
c() { printf '{"number":%s,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}' "$1" "$2"; }
echo "[$(c 5 Queued),$(c 6 Queued)]" >"$T/cards.json"
python3 -I "$S" >"$T/t1" 2>&1   # tick 1: start both routes
cat "$T/t1" >&2; echo "[$(c 5 Now),$(c 6 Now)]" >"$T/cards.json"
: >"$T/log"
OUT=$(ROUTE_CMD_TIMEOUT=1 python3 -I "$S" 2>&1)
LOG=$(cat "$T/log")
ROWS=$(python3 -I -c 'import sqlite3,sys
print(sqlite3.connect(sys.argv[1]).execute("select count(*) from routes").fetchone()[0])' "$T/routes.db")
F=0
chk() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; echo "$OUT"; F=1; fi; }
chk "second card status still ran" '[[ $LOG == *"act status 6 "* ]]'
chk "one line names card and TimeoutExpired" '[ "$(grep -c "#5 .*TimeoutExpired" <<<"$OUT")" = 1 ]'
chk "no step failed: check" '[[ $OUT != *"step failed: check"* ]]'
chk "both route rows kept" '[ "$ROWS" = 2 ]'
exit $F
