#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline tests for #4241: a conflicting PR whose owner is busy is
# rebased by an idle peer on the same host, named in a card note, and
# handed back after the run. No idle peer, a peer on another host, or
# red CI: the PR waits for its owner as before. S=path overrides the
# router (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; echo "      log: $LOG"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
sh_ start 'echo "start $* owner=$ROUTE_FIX_OWNER" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-$1 route-$2 >"$d/cmdline"; echo "4$2 777"'
sh_ stop 'rm -rf "$RT/proc/$3"'
sh_ act 'echo "act $*" >>"$RT/log"'
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
sh_ secretary 'exit 0'
sh_ unblock 'exit 0'
sh_ fakessh 'exit 255'
sh_ standing "exit 0"
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock XDG_STATE_HOME=$T/xdg
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export ROUTE_STANDING_CMD=$T/bin/standing; export ROUTE_SSH=$T/bin/fakessh ROUTE_SSH_TIMEOUT=2 ROUTE_ROSTER=$T/roster
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\ns\t1\tclaude4\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 16000000 kB\nMemAvailable: 12000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

c() { printf '{"number":%s,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}' "$1" "$2"; }
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
pr() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"%s","changes":false}]' "$1" >"$T/prs/5"; }
row() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT worker, state FROM routes WHERE card=5").fetchone())' "$T/routes.db"; }
# setup FIX EXTRA: claude2 owns card 5 (PR 12 in review) and runs card 7;
# EXTRA=busy4: claude4 runs card 8 too. Then PR 12 gets fix FIX.
setup() {
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$T/prs"/*; : >"$T/log"
  echo '[]' >"$T/cards.json"; pr ""
  printf '[%s]' "$(c 5 Queued)" >"$T/cards.json"; r
  printf '[%s]' "$(c 5 Now)" >"$T/cards.json"; r; rm -rf "$T/proc"/*; r
  if [ "$2" = busy4 ]; then printf '[%s,%s,%s]' "$(c 5 Review)" "$(c 7 Queued)" "$(c 8 Queued)" >"$T/cards.json"
  else printf '[%s,%s]' "$(c 5 Review)" "$(c 7 Queued)" >"$T/cards.json"; fi
  r; : >"$T/log"
  printf '%s' "$(sed 's/"Queued"/"Now"/g' "$T/cards.json")" >"$T/cards.json"
  pr "$1"; r
}
export ROUTE_WORKERS="claude2 claude4" ROUTE_REMOTE=0
setup conflict
chk "B1 busy owner, idle peer on the same host -> peer rebases" '[[ $LOG == *"start claude4 5 --fix u/pull/12 owner=claude2"* && $OUT == *"claude4 rebases it (#4241)"* ]]'
chk "B2 the card note names the borrower" '[[ $LOG == *"act note 5 claude4 rebases claude2"* ]]'
chk "B3 the route row runs as the peer" '[ "$(row)" = "('"'"'claude4'"'"', '"'"'running'"'"')" ]'
rm -rf "$T/proc/45"; : >"$T/log"; pr ""; r
chk "B4 the run ended -> PR back to the owner" '[[ $OUT == *"PR back to claude2 (#4241)"* ]] && [ "$(row)" = "('"'"'claude2'"'"', '"'"'review'"'"')" ]'
setup conflict busy4
chk "B5 no idle peer -> waits for the owner as now" '[[ $LOG != *"--fix"* && $OUT == *"PR needs a fix; worker busy, next run"* ]]'
setup "ci: tests"
chk "B6 red CI stays with the busy owner" '[[ $LOG != *"--fix"* && $OUT == *"worker busy, next run"* ]]'
ROUTE_REBASE_BORROW=off setup conflict
chk "B7 ROUTE_REBASE_BORROW=off -> no borrow" '[[ $LOG != *"--fix"* ]]'
export ROUTE_REMOTE=1; printf 'local claude2 1\nvps2 claude4 1\n' >"$T/roster"
setup conflict
chk "B8 the only peer is on another host -> waits" '[[ $LOG != *"--fix"* && $OUT == *"worker busy, next run"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
