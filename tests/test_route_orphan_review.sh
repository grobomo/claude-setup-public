#!/bin/bash
# Offline tests for #699: the router auto-reviews open worker PRs it
# has no route for (orphans), and a body-only edit after a "changes"
# verdict gets a review, not a fix run (#658, #635).
# S=path overrides the router, RP=path route-prs (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
export ROUTE_NO_SYSTEMD_RUN=1  # #2513: no real units in tests
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
RP=${RP:-"$D/tools/route-prs"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'if [ "$1" = --manager ]; then cat "$RT/mgr.json" 2>/dev/null || echo "[]"; exit; fi
if [ "$1" = --open ]; then cat "$RT/open.json" 2>/dev/null || echo "[]"; exit; fi
cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
sh_ start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 route-$2 >"$d/cmdline"; echo "4$2 777"'
sh_ stop 'rm -rf "$RT/proc/$3"'
sh_ act 'echo "act $*" >>"$RT/log"'
sh_ review 'echo "review $*" >>"$RT/log"; echo "verdict: $(cat "$RT/verdict" 2>/dev/null || echo no-blocking-findings)"'
sh_ save 'echo saved'
sh_ secretary 'exit 0'
sh_ unblock 'exit 0'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
# #1487: reviews run detached; fast fakes finish in-tick
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH
printf '#!/bin/bash\necho "nothing due"\n' >"$T/bin/nofile"; chmod +x "$T/bin/nofile"
export ROUTE_STANDING_CMD=$T/bin/nofile ROUTE_PLANNER_CMD=$T/bin/nofile  # #1272: never the real filer
export ROUTE_EXAM_AUTO=off  # #756: these tests do not sit exams
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

W='"worker-ok"'
NOW=$(date +%s)
card() { printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$1" "$2" >"$T/cards.json"; }
r() { : >"$T/log"; OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; LOG=$(cat "$T/log"); }
sql() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()' "$T/routes.db" "$1"; }
q() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("|".join(map(str, r)) for r in c.execute(sys.argv[2])))' "$T/routes.db" "$1"; }
# orphan PR 70 on card 7 (no route), head h7, body tag t7
open7() { printf '[{"number":70,"url":"u/pull/70","head":"h7","branch":"claude3/7-x","worker":"claude3","card":7,"bodytag":"%s"}]' "${1:-t7}" >"$T/open.json"; }

# O: orphans
rm -f "$T/routes.db"; card Done ""; open7; r --dry-run
chk "O1 dry-run: says it would review, writes nothing" '[[ $OUT == *"orphan PR 70 -> review"* && $OUT == *"would auto-review PR 70"* && -z $LOG ]] && [ -z "$(q "select pr from reviews")" ]'
r
chk "O2 orphan PR -> review run + row (head-BODYTAG)" '[[ $LOG == *"review 70"* ]] && [ "$(q "select pr,head,card,rc from reviews")" = "u/pull/70|h7-t7|7|0" ]'
chk "O3 log line names it" '[[ $OUT == *"orphan PR 70 -> review (#7, no route)"* ]]'
r
chk "O4 same head + body: no second review" '[[ $LOG != *review* ]]'
sql "update reviews set at=at-4000"; open7 t8; r
chk "O5 body edit: fresh review of the new key" '[[ $LOG == *"review 70"* ]] && [[ $(q "select head from reviews order by at") == *"h7-t8"* ]]'
open7 t9; ROUTE_REVIEW=off r
chk "O6 ROUTE_REVIEW=off: no review" '[[ $LOG != *review* && $OUT != *"orphan PR"* ]]'
touch "$STATE_DIR/STOP-ALL"; sql "update reviews set at=at-4000"; r
chk "O7 STOP-ALL: no review" '[[ $LOG != *review* ]]'
rm -f "$STATE_DIR/STOP-ALL"
# a card the router routes is not an orphan: check() owns it
# (card 7 on the board, its PR open: the review route stays)
printf '[{"number":7,"status":"In review","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$W" >"$T/cards.json"
printf '[{"number":70,"state":"OPEN","url":"u/pull/70","head":"h7","fix":"","changes":false,"ask_at":0,"bodytag":"t9"}]' >"$T/prs/7"
sql "insert or replace into routes(card, worker, started, pid, state, pr, st, miss) values(7,'claude2',0,0,'review','u/pull/70',0,0)"
r
chk "O8 card with a review route: not an orphan" '[[ $OUT == *"waiting for the auto reviewer"* && $OUT != *"orphan PR 70"* ]]'
rm -f "$T/open.json"

# B: body-only edit after a "changes" verdict (route 5 in review)
# pr TAG ASK_AT: open PR 12, head h1, a manager ask at ASK_AT
pr() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"","changes":true,"ask":"x","ask_at":%s,"bodytag":"%s"}]' "$2" "$1" >"$T/prs/5"; }
setup() {
  rm -f "$T/routes.db"; rm -rf "$T/proc"/*
  printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"","changes":false,"ask_at":0,"bodytag":"t1"}]' >"$T/prs/5"
  card Queued "$W"; r; card Now "$W"; r
  sql "delete from reviews"; sql "delete from fixes"
  # the "changes" review of h1 + body t1, posted 20 min ago
  sql "insert into reviews(pr,head,card,at,rc,verdict,tries,posted_at) values('u/pull/12','h1-t1',5,$((NOW-1300)),0,'changes',1,$((NOW-1200)))"
}
setup; pr t2 $((NOW-1200)); r
chk "B1 body-only edit after changes -> review, not fix" '[[ $LOG == *"review 12"* && $LOG != *start* ]]'
chk "B2 ...review row for the new body" '[[ $(q "select head||\":\"||verdict from reviews") == *"h1-t2:no-blocking-findings"* ]]'
setup; pr t1 $((NOW-1200)); r
chk "B3 same body as the changes review -> fix run" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $LOG != *review* ]]'
setup; pr t2 $((NOW-60)); r
chk "B4 manager ask after the review -> fix run" '[[ $LOG == *"start claude2 5 --fix"* && $LOG != *review* ]]'
setup; sql "update reviews set head='h0-t1'"; pr t2 $((NOW-1200)); r
chk "B5 changes was on an older commit -> fix run" '[[ $LOG == *"start claude2 5 --fix"* ]]'
setup; pr t2 $((NOW-1200)); r --dry-run
chk "B6 dry-run: would review, writes nothing" '[[ $OUT == *"would auto-review PR 12"* && -z $LOG ]] && [ "$(q "select count(*) from reviews")" = 1 ]'
# #1344: a manager send-back marker (ask_at) on the same head,
# newer than the posted review, survives a body-only edit.
setup; pr t2 $((NOW-1080)); r
chk "B7 send-back 2 min after the review + body edit -> fix run" '[[ $LOG == *"start claude2 5 --fix"* && $LOG != *review* ]]'
setup; sql "update reviews set posted_at=NULL"; pr t2 $((NOW-600)); r
chk "B8 review never posted: send-back after its start -> fix run" '[[ $LOG == *"start claude2 5 --fix"* && $LOG != *review* ]]'
setup; pr t2 $((NOW-1200+30)); r
chk "B9 own post stamp skew (<60 s) still counts as answered" '[[ $LOG == *"review 12"* && $LOG != *start* ]]'

# P (#747): posted_at is the real post time, not the tick start.
# A slow post (fake act sleeps 2 s) must show up in posted_at.
sh_ act 'echo "act $*" >>"$RT/log"; [ "$1" = reviewpost ] && sleep 2; exit 0'
echo changes >"$T/verdict"
setup; sql "delete from reviews"; T0=$(date +%s); r
PA=$(q "select posted_at from reviews where head='h1-t1'")
chk "P1 posted_at is the post time (>= start + 2 s)" '[ -n "$PA" ] && [ "$PA" -ge $((T0+2)) ]'
rm -f "$T/verdict"
sh_ act 'echo "act $*" >>"$RT/log"'

# R: route-prs --open (fake gh)
cat >"$T/bin/gh" <<'EOF2'
#!/bin/bash
echo "$*" >"$RT/gh-args"
echo '[{"number":1,"url":"u1","headRefName":"claude2/185-x","headRefOid":"h1","body":"b"},
{"number":2,"url":"u2","headRefName":"feature/x","headRefOid":"h2","body":""},
{"number":3,"url":"u3","headRefName":"claude3/18-z","headRefOid":"h3"}]'
EOF2
chmod +x "$T/bin/gh"; echo "PUBLIC_REPO=OWNER/PUB" >"$T/board.env"
OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env "$RP" --open 2>&1); RC=$?
TAGB=$(printf b | sha256sum | cut -c1-8)
chk "R1 --open: worker branches only, card + body tag" '[ $RC = 0 ] && [ "$OUT" = "[{\"number\": 1, \"url\": \"u1\", \"head\": \"h1\", \"branch\": \"claude2/185-x\", \"worker\": \"claude2\", \"card\": 185, \"bodytag\": \"'"$TAGB"'\"}, {\"number\": 3, \"url\": \"u3\", \"head\": \"h3\", \"branch\": \"claude3/18-z\", \"worker\": \"claude3\", \"card\": 18, \"bodytag\": \"e3b0c442\"}]" ]'
chk "R2 --open: one light call, open PRs, no checks" '[[ $(cat "$T/gh-args") == *"-R OWNER/PUB --state open"* && $(cat "$T/gh-args") != *statusCheckRollup* ]]'
OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env "$RP" --open x 2>&1); RC=$?
chk "R3 --open with an extra arg -> usage, exit 2" '[ $RC = 2 ]'

# N (#1509): a new head is reviewed after 5 min, not 1 h
# prior review (no "changes") of an older head, 10 min ago
npr() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"","changes":false,"ask_at":0,"bodytag":"t1"}]' >"$T/prs/5"; }
nsetup() { setup; sql "delete from reviews"
  sql "insert into reviews(pr,head,card,at,rc,verdict,tries) values('u/pull/12','h0-t1',5,$((NOW-600)),0,'no-blocking-findings',1)"; }
nsetup; npr; r
chk "N1 new head after a manager send-back, 10 min later: review" '[[ $LOG == *"review 12"* ]]'
nsetup; sql "update reviews set at=$((NOW-100))"; npr; r
chk "N2 new head 100 s after the last review: waits" '[[ $LOG != *review* ]]'
nsetup; sql "update reviews set head='h1-t1', rc=2, verdict=''"; npr; r
chk "N3 same head, retry within 1 h: waits" '[[ $LOG != *review* ]]'

# M (#1629): the manager's own PRs (no worker branch) reach the heartbeat
# review list once CI is done; pending and approved ones do not.
hb() { python3 -I -c 'import json,sys
print(" ".join("%s:%s:%s" % (x["worker"], x["pr"], x["head"]) for x in json.load(open(sys.argv[1]))["review"]))' "$STATE_DIR/router-heartbeat.json"; }
mgr() { printf '[{"number":%s,"url":"u/pull/%s","head":"hm%s000000000","branch":"manager/rca","pending":%s}]' "$1" "$1" "$1" "$2" >"$T/mgr.json"; }
rm -f "$T/routes.db"; card Done ""; rm -f "$T/open.json"; mgr 80 false; r
chk "M1 manager PR, CI done: in the heartbeat review list" '[[ $(hb) == *"manager:u/pull/80:hm80000000000"* ]]'
mgr 80 true; r
chk "M2 manager PR, CI pending: not listed" '[[ $(hb) != *u/pull/80* ]]'
mkdir -p "$T/rev"; : >"$T/rev/pr-80-hm8000000000.ok"; mgr 80 false; r
chk "M3 manager PR with an approve-pr .ok: not listed" '[[ $(hb) != *u/pull/80* ]]'
rm -f "$T/rev/pr-80-hm8000000000.ok"; : >"$T/mgr.json"; r
chk "M4 empty reply: nothing listed, no crash" '[[ $(hb) != *manager* ]]'

echo "passed $P failed $F"; [ "$F" = 0 ]
