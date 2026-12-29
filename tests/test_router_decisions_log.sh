#!/bin/bash
# #3892: the router writes one JSON line per card or worker choice to
# STATE/router-decisions.jsonl. A fake tick starts one card, holds one
# and stops one. S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
export ROUTE_NO_SYSTEMD_RUN=1
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state" "$T/exam/results"
w() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; chmod +x "$T/bin/$1"; }
w cards 'cat "$RT/cards.json"'
w prs 'echo "[]"'
w start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 "route-$2" >"$d/cmdline"; echo "4$2 777"'
w stop 'echo "stop $*" >>"$RT/log"; rm -rf "$RT/proc/$3"'
w save 'echo "saved: pushed 1 commit(s) to $1/$2-x"'
w act 'exit 0'
w board 'echo "Queued: #101 x"'
w nofile 'echo "nothing due"'
w files 'cat "$RT/files-$2" 2>/dev/null; exit 0'
w secretary 'exit 0'
w hint 'exit 0'
w browser 'exit 0'
w gate 'cat >/dev/null'
w unblock 'exit 0'
w as-worker 'u=$1; shift 2; HOME=$RT exec "$@"'
for x in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$x" >>"$T/exam/results/results.tsv"; done
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.50 1.00 1.00 1/200 999" >"$T/loadavg"
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state PATH=$T/bin:$PATH
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs ROUTE_START_CMD=$T/bin/start
export ROUTE_STOP_CMD=$T/bin/stop ROUTE_SAVE_CMD=$T/bin/save ROUTE_ACT_CMD=$T/bin/act
export ROUTE_BOARD_CMD=$T/bin/board ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS="claude2 claude3"
export ROUTE_PR_FILES_CMD="echo []" ROUTE_FILES_CMD="$T/bin/files --files" EXAM=$T/exam
export ROUTE_SECRETARY_CMD=$T/bin/secretary ROUTE_HINT_CMD="$T/bin/hint --hint"
export ROUTE_BROWSER_CMD="$T/bin/browser --browser" ROUTE_CLAIM_GATE_CMD=$T/bin/gate
export ROUTE_UNBLOCK_CMD=$T/bin/unblock AS_WORKER=$T/bin/as-worker ROUTE_MEMINFO=$T/meminfo
export ROUTE_LOADAVG=$T/loadavg ROUTE_STANDING_CMD=$T/bin/nofile ROUTE_PLANNER_CMD=$T/bin/nofile
export ROUTE_EXAM_AUTO=off ROUTE_PROPOSE_ADD_WORKER=off ROUTE_P0_SPLIT=off ROUTE_SPLIT_KICK=off
export ROUTE_REVIEW_JOBS=$T/jobs REVIEW_DIR=$T/rev
: >"$T/limits.csv"; : >"$T/log"
card() { printf '{"number":%s,"status":"%s","prio":%s,"pin":false,"state":"OPEN","labels":["worker-ok"]}' "$1" "$2" "$3"; }
r() { OUT=$(python3 -I "$S" "$@" 2>&1); }
J=$T/state/router-decisions.jsonl
q() { python3 -I -c 'import json,sys
rows=[json.loads(l) for l in open(sys.argv[1])]
print(eval(sys.argv[2]))' "$J" "$1"; }

# tick 1: card 6 starts
echo "[$(card 6 Queued 1)]" >"$T/cards.json"; r
chk "1 start writes one JSON line with all fields" '[ "$(q "len(rows)")" = 1 ] && [ "$(q "sorted(rows[0])==[\"action\",\"card\",\"pr\",\"rule\",\"text\",\"time\",\"worker\"]")" = True ] && [ "$(q "rows[0][\"action\"]+rows[0][\"worker\"]+str(rows[0][\"card\"])")" = startclaude26 ]'
chk "1b the plain line is still printed" '[[ $OUT == *"claude2: gets #6"* ]]'
# tick 2: card 9 overlaps card 6 (in Now): held, names #6
echo "[$(card 6 Now 1),$(card 9 Queued 2)]" >"$T/cards.json"
echo "a.txt" >"$T/files-6"; echo "a.txt" >"$T/files-9"; r
chk "2 hold writes a line naming rule #6" '[ "$(q "[x[\"rule\"] for x in rows if x[\"action\"]==\"hold\"][0]")" = "#6" ] && [[ $OUT == *"#9 held: file overlap with #6"* ]]'
# tick 3: stop-all
r --stop-all
chk "3 stop writes a stop line for card 6" '[ "$(q "[x[\"card\"] for x in rows if x[\"action\"]==\"stop\"][0]")" = 6 ] && [[ $OUT == *"#6 claude2: stop-all -> save, stop, free"* ]]'
chk "3b three lines in all, each with time" '[ "$(q "len(rows)")" = 3 ] && [ "$(q "all(x[\"time\"]>0 for x in rows)")" = True ]'
# age: a line older than 7 days is gone after the next write
python3 -I -c 'import json,sys,time
p=sys.argv[1]; L=[json.loads(l) for l in open(p)]; L[0]["time"]=int(time.time())-8*86400
open(p,"w").write("".join(json.dumps(x)+"\n" for x in L))' "$J"
echo "[$(card 6 Queued 1)]" >"$T/cards.json"; rm -f "$T/routes.db"; r
chk "4 a line older than 7 days is dropped at the next write" '[ "$(q "len([x for x in rows if x[\"time\"]<__import__(\"time\").time()-86400])")" = 0 ] && [ "$(q "len(rows)")" = 3 ]'
chk "4b a dry run writes nothing" 'n=$(wc -l <"$J"); r --dry-run; [ "$(wc -l <"$J")" = "$n" ]'
# guard: no '#{card} {worker}:' print outside the shared helper
chk "5 guard: no print of a '#{card} {worker}:' line outside say()" '! grep -n "print(f\"#{card} {worker}:" "$S"'
[ -n "${KEEP:-}" ] && cp "$J" "$KEEP"
echo "$P passed, $F failed"; [ "$F" = 0 ]
