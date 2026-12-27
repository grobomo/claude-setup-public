#!/bin/bash
# Offline tests for #1518: a run that pushed to the PR named in the
# card ("push to PR N, no new PR") is not a no-PR failure.
# S=path overrides the router (mutation checks).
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
sh_ start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 route-$2 >"$d/cmdline"; echo "4$2 777"'
sh_ stop 'rm -rf "$RT/proc/$3"'
sh_ act 'echo "act $*" >>"$RT/log"'
sh_ secretary 'exit 0'
sh_ unblock 'exit 0'
sh_ body 'cat "$RT/body" 2>/dev/null'
sh_ openprs 'cat "$RT/openprs" 2>/dev/null'
sh_ prview 'echo "$*" >"$RT/prview.args"; cat "$RT/prview.json"'
chmod +x "$T"/bin/*
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export ROUTE_UNBLOCK_CMD=$T/bin/unblock ROUTE_CARDBODY_CMD=$T/bin/body
export ROUTE_OPENPRS_CMD=$T/bin/openprs ROUTE_PRVIEW_CMD=$T/bin/prview XDG_STATE_HOME=$T/xdg
printf 'PUBLIC_REPO=own/repo\n' >"$T/board.env"; export BOARD_CONFIG=$T/board.env
export ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2 ROUTE_OUT=$T/out
export PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off EXAM=$T/exam
export ROUTE_PROPOSE_ADD_WORKER=off ROUTE_P0_SPLIT=off ROUTE_P0_GRACE_S=0
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$T/exam/results/results.tsv"
W='"worker-ok"'
card() { printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$1" "$W" >"$T/cards.json"; }
r() { OUT=$(python3 -I "$S" 2>&1); RC=$?; LOG=$(cat "$T/log"); }
rows() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s"%r for r in c.execute("select card,worker,state from routes")))' "$T/routes.db"; }
fails() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s=%s"%r for r in c.execute("select card,n from fails")))' "$T/routes.db"; }
# run START: card 5 routed, worker ends, then one tick sees it gone
# prv STATE MERGEDAT COMMITDATE: what gh pr view N prints
prv() { printf '{"url":"u/pull/9","state":"%s","mergedAt":"%s","commits":[{"committedDate":"%s"}]}' "$1" "$2" "$3" >"$T/prview.json"; }
setup() {
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$T/body" "$T/openprs"; : >"$T/log"
  card Queued; r; card Now; rm -rf "$T/proc"/*
}
OLD=2000-01-01T00:00:00Z; NEW=2099-01-01T00:00:00Z
BODY="Plan: push to PR 9's branch, no new PR."

setup; echo "$BODY" >"$T/body"; prv OPEN "" $NEW; r
chk "T1 push to open PR -> review, no fail row" '[[ $OUT == *"pushed to PR 9"* && $OUT != *"ended with no PR"* ]] && [ "$(rows)" = "5:claude2:review" ] && [ -z "$(fails)" ]'
setup; echo "$BODY" >"$T/body"; prv MERGED $NEW $OLD; r
chk "T2 target merged after start -> free, no fail" '[[ $OUT == *"pushed to PR 9"* ]] && [ -z "$(rows)" ] && [ -z "$(fails)" ]'
setup; echo "$BODY" >"$T/body"; prv OPEN "" $OLD; r
chk "T3 no new commit -> failure 1 as today" '[[ $OUT == *"ended with no PR (failure 1)"* ]] && [ "$(fails)" = "5=1" ]'
setup; echo "Plan: open a PR with the fix." >"$T/body"; prv OPEN "" $NEW; r
chk "T4 card without a target PR -> unchanged" '[[ $OUT == *"ended with no PR (failure 1)"* ]] && [ "$(fails)" = "5=1" ]'
setup; echo "$BODY" >"$T/body"
printf '{"url":"u/pull/9","state":"OPEN","mergedAt":"","commits":[{"committedDate":"%s","messageHeadline":"Merge branch '"'"'main'"'"' into x"}]}' $NEW >"$T/prview.json"; r
chk "T5 update-branch merge commit only -> failure 1" '[[ $OUT == *"ended with no PR (failure 1)"* ]] && [ "$(fails)" = "5=1" ]'
setup; echo "$BODY" >"$T/body"
printf '{"url":"u/pull/9","state":"OPEN","mergedAt":"","commits":[{"committedDate":"%s","parents":[1,2]}]}' $NEW >"$T/prview.json"; r
chk "T6 2-parent commit only -> failure 1" '[ "$(fails)" = "5=1" ]'
setup; echo "$BODY" >"$T/body"
printf '{"url":"u/pull/9","state":"OPEN","mergedAt":"","commits":[{"committedDate":"%s","messageHeadline":"Merge branch main"},{"committedDate":"%s","messageHeadline":"#1 fix"}]}' $NEW $NEW >"$T/prview.json"; r
chk "T7 merge plus real push -> review" '[ "$(rows)" = "5:claude2:review" ]'
chk "T8 -R repo from board.env reaches gh pr view" '[[ $(cat "$T/prview.args") == "9 -R own/repo "* ]]'
setup; echo "$BODY" >"$T/body"; prv OPEN "" $NEW; : >"$T/board.env"; r
chk "T9 no PUBLIC_REPO -> no guess, failure 1" '[ "$(fails)" = "5=1" ]'
# #2327: card names no PR; another worker's open PR for card 5
printf 'PUBLIC_REPO=own/repo\n' >"$T/board.env"
setup; echo "no pr named" >"$T/body"; echo "9 claude6/5-x" >"$T/openprs"; prv OPEN "" $NEW; r
chk "T10 other worker PR got commit -> review, no fail" '[[ $OUT == *"pushed to PR 9"* ]] && [ "$(rows)" = "5:claude2:review" ] && [ -z "$(fails)" ]'
setup; echo "no pr named" >"$T/body"; echo "9 claude6/5-x" >"$T/openprs"; prv OPEN "" $OLD; r
chk "T11 other worker PR commit before start -> failure 1" '[ "$(fails)" = "5=1" ]'
setup; echo "no pr named" >"$T/body"; echo "9 claude6/55-x" >"$T/openprs"; prv OPEN "" $NEW; r
chk "T12 other card's branch (55-) ignored -> failure 1" '[ "$(fails)" = "5=1" ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
