#!/bin/bash
# Offline tests for #1572: p0-standby carries sub "in-review" (every open
# p0-of-N card in Queued/Now has an open PR) or "none-startable".
# S=path overrides the router (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state" "$T/out" "$T/exam/results"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
sh_ start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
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
export EXAM=$T/exam
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

SUB='"state":"OPEN","labels":["worker-ok","p0-of-9"]'
# cards 5,6: Queued p0-of-9 sub-cards; $1 = extra card JSON; the P0 card 9 is Now
cards() { printf '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]},{"number":5,"status":"%s","prio":1,"pin":false,%s},{"number":6,"status":"%s","prio":1,"pin":false,%s}%s]' "$1" "$SUB" "$1" "$SUB" "$2" >"$T/cards.json"; }
blk() { sed -i 's/"number":6,\(.*\)"worker-ok"/"number":6,\1"worker-ok","blocked"/' "$T/cards.json"; }
pr() { printf '[{"number":%s,"state":"OPEN","url":"u/pull/%s","head":"h","fix":"","changes":false,"ask_at":%s}]' "$2" "$2" "$(date +%s)" >"$T/prs/$1"; }
hb() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["workers"]["claude2"].get(sys.argv[2],""))' "$T/state/router-heartbeat.json" "$1"; }
r() { OUT=$(python3 -I "$S" 2>&1); }
setup() {  # $1: which cards get an open PR (space list)
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$T/prs"/* "$STATE_DIR"/P0*; : >"$T/log"
  cards Queued ""; for n in $1; do pr "$n" 1$n; done; r
  rm -rf "$T/proc"/*
  printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  cards Queued ""
}

setup "5 6"; r; r
chk "S1 both sub-cards have an open PR -> sub in-review" '[ "$(hb state)" = p0-standby ] && [ "$(hb sub)" = in-review ] && [ "$(hb prs)" = 2 ]'
chk "S2 tick row carries sub" 'grep -q "\"sub\": \"in-review\"" "$T/state/router-worker-ticks.jsonl"'
chk "S3 alarm text says merges, not no P0 card" 'grep -q "P0 work waits on merges (2 PRs)" "$T/log" && ! grep -q "with no P0 card" "$T/log"'
setup "5"; blk; r; r
chk "S4 one sub-card without a PR -> none-startable" '[ "$(hb state)" = p0-standby ] && [ "$(hb sub)" = none-startable ]'
chk "S5 none-startable keeps the old alarm text" 'grep -q "no P0 card to start" "$T/log"'

# #1677: unlabeled sub-cards named in the title; 7 labeled, 8 unlabeled, 10 not P0 work (no worker-ok)
setup "5"; blk
python3 -I - "$T/cards.json" <<'PY'
import json,sys
c=json.load(open(sys.argv[1]))
b={"state":"OPEN","status":"Queued","prio":1,"pin":False}
c.append(dict(b,number=7,title="x (#9 S5)",labels=["worker-ok","p0-of-9","blocked"]))
c.append(dict(b,number=8,title="y (#9 S6)",labels=["worker-ok"]))
c.append(dict(b,number=10,title="z from #9",labels=[]))
c.append(dict(b,number=11,title="w #99 thing",labels=["worker-ok"]))
json.dump(c,open(sys.argv[1],"w"))
PY
: >"$T/log"; r; r; r
chk "U1 line names only the unlabeled card" 'grep -q "^#8 names #9 but lacks p0-of-9" <<<"$OUT" && ! grep -q "^#7 names\|^#10 names\|^#11 names" <<<"$OUT"'
chk "U2 one secretary item, once over three ticks" '[ "$(grep -c "^sec .*#8 lacks p0-of-9" "$T/log")" = 1 ] && ! grep -q "^sec .*#7 lacks" "$T/log"'
echo "passed $P failed $F"; [ "$F" = 0 ]
