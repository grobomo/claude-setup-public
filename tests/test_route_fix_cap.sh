#!/bin/bash
# Offline tests for #547: the router's fix-run cap (MAX_FIXES=2)
# must not strand a PR: a newer "changes" review starts one more
# run, a P0 conflict is a (bounded) rebase, a cap hit queues one
# secretary item, and merge-sweep tells the truth about it.
# S=path overrides the router, W=path the sweep (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
SW=${SW:-"$D/tools/route-merge-green-prs"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state"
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
sh_ secretary 'if [ "$1" = add-local ]; then echo "$*" >>"$RT/sec.log"; exit 0; fi; exit 0'
sh_ unblock 'exit 0'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock
export XDG_STATE_HOME=$T/xdg  # #1363: own merge lock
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
export ROUTE_PROPOSE_ADD_WORKER=off ROUTE_ASSIGNMENT_CHECK=off  # #2466: no spawn per run
export ROUTE_EXAM_AUTO=off  # #756: these tests do not sit exams
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

W='"worker-ok"'
card() { printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$1" "$2" >"$T/cards.json"; }
r() { OUT=$(python3 -I "$S" 2>&1); RC=$?; LOG=$(cat "$T/log"); SEC=$(cat "$T/sec.log" 2>/dev/null); }
sql() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()' "$T/routes.db" "$1"; }
fx() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s" % r for r in c.execute("select n,noted from fixes")), "rb=" + ",".join(str(r[0]) for r in c.execute("select n from rebases")))' "$T/routes.db"; }
# pr FIX ASK_AT: open PR 12, head h1, a "changes" review at ASK_AT
pr() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"%s","changes":%s,"ask":"rebase","ask_at":%s}]' \
  "$1" "$([ "${2:-0}" = 0 ] && echo false || echo true)" "${2:-0}" >"$T/prs/5"; }
# setup LABELS FIXN: route 5 in review, fix runs used
setup() {
  rm -rf "$T/routes.db" "$T/log" "$T/sec.log" "$T/proc"/* "$STATE_DIR/P0"; : >"$T/log"
  card Queued "$1"; pr ""; r; card Now "$1"; r
  rm -rf "$T/proc"/*; r; : >"$T/log"; rm -f "$T/sec.log"
  sql "insert or replace into fixes(pr,card,n,noted,last,head) values('u/pull/12',5,$2,0,$(( $(date +%s) - 3000 )),'h1')"
}
NOW=$(date +%s)

# 1: newer changes review, same head, cap used -> one extra run
setup "$W" 2; pr "" "$NOW"; r
chk "C1 cap used + newer review, same head -> run" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* ]] && [[ $(fx) == "3:0 rb=" ]]'
chk "C2 extra run says so" '[[ $OUT == *"extra: new manager ask"* ]]'
rm -rf "$T/proc"/*; r; : >"$T/log"; pr "" "$NOW"; sql "update fixes set last=$((NOW + 5))"; r
chk "C3 same review again: no 2nd run (never a loop)" '[[ $LOG != *start* ]]'
chk "C4 ...cap hit: one secretary item" '[ "$(grep -c "fix cap hit, needs a hand" <<<"$SEC")" = 1 ] && [[ $SEC == *"#5 PR 12: fix cap hit"* ]]'
: >"$T/log"; rm -f "$T/sec.log"; r
chk "C5 cap hit again: no 2nd item" '[ -z "$SEC" ]'

# 2: review OLDER than the last run is not a new ask
setup "$W" 2; pr "" "$((NOW - 9000))"; r
chk "C6 old review: no run, item queued" '[[ $LOG != *start* && $SEC == *"fix cap hit"* ]]'

# 3: conflict at cap on a P0 card: rebase runs, not counted
P0=$STATE_DIR/P0
setup "$W,\"p0-of-9\"" 2; printf '{"card":9,"when":%s}' "$NOW" >"$P0"; pr conflict; r
chk "C7 P0 conflict at cap -> run, n stays 2" '[[ $LOG == *"start claude2 5 --fix"* ]] && [[ $(fx) == "2:0 rb=1" ]]'
for i in 2 3 4 5 6; do rm -rf "$T/proc"/*; r; : >"$T/log"; sql "update fixes set last=last-900"; r; done
chk "C8 P0: 6 rebases (3 + 3 P0) all run, n stays 2" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "2:0 rb=6" && $OUT == *"rebase run 6 of 6"* ]]'
rm -rf "$T/proc"/*; r; : >"$T/log"; sql "update fixes set last=last-900"; r
chk "C8b P0 limit hit -> 7th blocked, item queued" '[[ $LOG != *start* && $(fx) == "2:1 rb=6" && $SEC == *"fix cap hit"* ]]'
# #1579: the item names the conflicting files (fake helper)
printf '#!/bin/bash\necho "wiki/README.md tools/x"\n' >"$T/bin/cf"; chmod +x "$T/bin/cf"
setup "$W,\"p0-of-9\"" 2; sql "insert into rebases(pr,n) values('u/pull/12',6)"; pr conflict; ROUTE_CONFLICT_CMD=$T/bin/cf r
chk "C8c P0 limit hit: item names the conflicting files" '[[ $SEC == *"Conflicting files: wiki/README.md tools/x."* ]]'
# P0 label only (P0 file gone): still gets the P0 limit
setup "$W,\"p0-of-9\"" 2; sql "insert into rebases(pr,n) values('u/pull/12',3)"; pr conflict; r
chk "C8d p0-of label, 4th rebase -> run" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "2:0 rb=4" ]]'

# 4 (#667): conflict at cap on a non-P0 card: rebase runs too
setup "$W" 2; pr conflict; r
chk "C9 non-P0 conflict at cap -> rebase run, n stays 2" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "2:0 rb=1" && $OUT == *"rebase run 1 of 3"* ]]'
for i in 2 3 4; do rm -rf "$T/proc"/*; r; : >"$T/log"; sql "update fixes set last=last-900"; r; done
chk "C9c non-P0: 4th rebase blocked, item queued" '[[ $LOG != *start* && $(fx) == "2:1 rb=3" && $SEC == *"fix cap hit"* ]]'
# a changes ask on a conflicting PR past the cap: ONE run
rm -rf "$T/proc"/*; : >"$T/log"; pr conflict "$((NOW + 60))"; r
chk "C9d changes ask on conflicting capped PR -> one run" '[[ $LOG == *"start claude2 5 --fix"* && $OUT == *"extra: new manager ask"* ]]'
rm -rf "$T/proc"/*; : >"$T/log"; r
chk "C9e same ask again: no second run" '[[ $LOG != *start* ]]'
# P0 file for another card, red checks (not conflict) on a p0-of card: capped
setup "$W,\"p0-of-9\"" 2; printf '{"card":9,"when":%s}' "$NOW" >"$P0"; pr "ci: tests"; r
chk "C10 P0 red CI at cap -> no run (only conflicts bypass)" '[[ $LOG != *start* ]]'
rm -f "$P0"
# #706: red CI at cap + newer changes review -> ONE run
setup "$W" 2; pr "ci: tests" "$NOW"; r
chk "R1 red CI at cap + newer review -> run" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "3:0 rb=" ]]'
rm -rf "$T/proc"/*; : >"$T/log"; r
chk "R2 next tick: no second run" '[[ $LOG != *start* ]]'
# red CI at cap + new head + changes review (#374 clause)
setup "$W" 2; sql "update fixes set head='h0', last=$((NOW + 5))"; pr "ci: tests" "$((NOW - 9000))"; r
chk "R3 red CI, new head, changes -> one run" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "3:0 rb=" ]]'

# 6 (#676): a fix run killed by the usage limit is not counted
lim() { # MSG: the fix run ends; its last message is MSG
  rm -rf "$T/proc"/*; : >"$T/log"; rm -rf "$STATE_DIR/LIMIT-ONE"
  printf '{"result":"%s"}' "$1" >"$T/out/5.out"; r; }
setup "$W" 0; pr "ci: tests"; r; : >"$T/log"
lim "You've hit your weekly limit - resets 7pm (America/Chicago)"
chk "lim-1 limit-hit fix run: fix count back to 0" '[[ $(fx) == "0:0 rb=" ]]'
chk "lim-2 worker paused: LIMIT-ONE holds a future epoch" '[ "$(cat "$STATE_DIR/LIMIT-ONE/claude2")" -gt "$NOW" ]'
r
chk "lim-3 next tick: no start while limited" '[[ $LOG != *start* ]]'
echo $((NOW - 5)) >"$STATE_DIR/LIMIT-ONE/claude2"; r
chk "lim-4 after the reset time: fix run starts, n=1" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "1:0 rb=" ]]'
setup "$W" 0; pr "ci: tests"; r; lim "all done, PR pushed"
chk "lim-5 normal end: fix count stays 1, no pause" '[[ $(fx) == "1:0 rb=" && ! -e $STATE_DIR/LIMIT-ONE/claude2 ]]'
setup "$W" 1; pr "ci: tests"; r; lim "You have hit your weekly limit"
chk "lim-6 no reset time: paused ~1h, n given back" '[[ $(fx) == "1:0 rb=" ]] && [ "$(cat "$STATE_DIR/LIMIT-ONE/claude2")" -gt "$((NOW + 3000))" ]'
rm -rf "$STATE_DIR/LIMIT-ONE"; setup "$W" 0; pr "ci: tests"; r; lim "You've hit your weekly limit $(printf '\xc2\xb7') resets 7pm (America/Chicago)"
chk "lim-7 real text (middle dot): paused to the reset, n given back" '[[ $(fx) == "0:0 rb=" ]] && [ "$(cat "$STATE_DIR/LIMIT-ONE/claude2")" -gt "$NOW" ] && [ "$(cat "$STATE_DIR/LIMIT-ONE/claude2")" -le "$((NOW + 90000))" ]'
rm -rf "$T/out/5.out" "$STATE_DIR/LIMIT-ONE"

# 5: merge-sweep wording
mkdir -p "$T/sweep"
sh_ gh 'echo "[{\"number\":12,\"headRefName\":\"claude2/5-x\",\"headRefOid\":\"abc\",\"isDraft\":false,\"mergeable\":\"CONFLICTING\",\"mergeStateStatus\":\"DIRTY\",\"statusCheckRollup\":[]}]"'
chmod +x "$T/bin/gh"
sweep() { OUT=$(PR_REPO=o/p GH=$T/bin/gh GH_CMD=$T/bin/gh STATE_DIR=$T/sweep ROUTE_DB=$T/routes.db python3 -I "$SW" --dry-run 2>&1); }
setup "$W" 2; sql "update fixes set noted=0"; sweep
chk "S1 conflict, not capped: worker rebases it" '[[ $OUT == *"its worker rebases it"* ]]'
sql "update fixes set noted=1"; sweep
chk "S2 conflict, cap hit: does NOT say worker rebases" '[[ $OUT == *"fix cap hit"* && $OUT != *"worker rebases it"* ]]'
rm -f "$T/routes.db"; sweep
chk "S3 no router db: old wording" '[[ $OUT == *"its worker rebases it"* ]]'

# 6 (#684): a capped PR that needs no fix any more clears noted
setup "$W" 2; sql "update fixes set noted=1"; pr ""; r
chk "N1 green PR, was noted: noted back to 0" '[[ $(fx) == "2:0 rb=" ]]'
sql "update fixes set noted=1"; pr "ci: tests"; r
chk "N2 red PR at cap: stays noted" '[[ $(fx) == "2:1 rb=" ]]'

# 7 (#1065, RCA 0029): extra runs past the cap are bounded (MAX_FIXES + 3)
setup "$W" 4; pr "" "$((NOW + 60))"; r
chk "B1 n=4 (2nd extra) + newer review -> run, n=5" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "5:0 rb=" ]]'
setup "$W" 5; pr "" "$((NOW + 60))"; r
chk "B2 n=5 (bound) + newer changes review -> NO run" '[[ $LOG != *start* && $(fx) == "5:1 rb=" ]]'
chk "B3 ...item says take over or split" '[[ $SEC == *"take over or split"* ]]'
setup "$W" 5; sql "update fixes set head='h0'"; pr "ci: tests" "$((NOW + 60))"; r
chk "B4 n=5, new head + changes -> still NO run" '[[ $LOG != *start* ]]'
setup "$W" 5; pr conflict; r
chk "B5 n=5: a conflict is still a rebase run" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "5:0 rb=1" ]]'
# a PR that keeps getting newer reviews: total runs stop at the bound
setup "$W" 2; runs=0
for i in 1 2 3 4 5 6 7 8; do
  rm -rf "$T/proc"/*; : >"$T/log"; pr "" "$((NOW + 100 * i))"; sql "update fixes set last=$((NOW + 100 * i - 3000))"; r
  [[ $LOG == *start* ]] && runs=$((runs+1))
done
chk "B6 8 newer reviews in a row: exactly 3 extra runs" '[ "$runs" = 3 ] && [[ $(fx) == "5:1 rb=" ]]'

# 7 (#1068): a handed-back run releases its own counter (by kind, not by n)
setup "$W" 2; sql "insert into rebases(pr,n) values('u/pull/12',1)"; pr "ci: tests" "$NOW"; r
chk "K1 extra fix run with rb=1: n=3, rb=1" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "3:0 rb=1" ]]'
lim "You've hit your weekly limit - resets 7pm (America/Chicago)"
chk "K2 extra fix run handed back: fixes 2, rebases still 1" '[[ $(fx) == "2:0 rb=1" ]]'
rm -rf "$STATE_DIR/LIMIT-ONE"; setup "$W" 3; pr conflict; r
chk "K3 rebase run at n=3: n stays 3, rb=1" '[[ $LOG == *"start claude2 5 --fix"* && $(fx) == "3:0 rb=1" ]]'
lim "You've hit your weekly limit - resets 7pm (America/Chicago)"
chk "K4 rebase run handed back: rebases 0, fixes still 3" '[[ $(fx) == "3:0 rb=0" ]]'
rm -rf "$T/out/5.out" "$STATE_DIR/LIMIT-ONE"

# 8 (#1507): P0 on, a standby worker takes the rebase of a non-P0 PR
setup "$W" 0; printf '{"card":9,"when":%s}' "$NOW" >"$P0"; pr conflict; r
chk "SB1 P0 on, no P0 card, sent-back non-P0 PR -> rebase run on the standby worker" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $OUT == *"standby-fix #5"* ]]'
chk "SB2 tick note: state busy, why standby-fix #5" 'tail -1 "$STATE_DIR/router-worker-ticks.jsonl" | grep -q "\"state\": \"busy\".*\"why\": \"standby-fix #5\""'
# a free P0 card goes first: the fix stays held
setup "$W" 0; printf '{"card":9,"when":%s}' "$NOW" >"$P0"; pr conflict
printf '[{"number":5,"status":"Now","prio":3,"pin":false,"state":"OPEN","labels":[%s]},{"number":9,"status":"Queued","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$W" "$W" >"$T/cards.json"; r
chk "SB3 free P0 card -> P0 card wins, no fix run" '[[ $LOG == *"start claude2 9"* && $LOG != *"--fix"* ]]'
rm -f "$P0"

# 9 (#1584): no repeat cap alerts; none for an approved PR
# pq HEAD FIX OK_HEAD: PR 12 on HEAD, red when FIX is set
pq() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"%s","fix":"%s","changes":false,"ok_head":%s}]' "$1" "$2" "${3:-false}" >"$T/prs/5"; }
H1=aaaaaaaaaaaa1; H2=bbbbbbbbbbbb2
setup "$W" 2; sql "update fixes set head='$H1'"; pq "$H1" red; r
chk "A1 cap hit on H1: one item" '[ "$(grep -c "fix cap hit" <<<"$SEC")" = 1 ]'
pq "$H1" ""; r; pq "$H1" red; rm -f "$T/sec.log"; r
chk "A2 clean -> red flip, same head: no 2nd item" '[ -z "$SEC" ] && [[ $(fx) == "2:1 rb=" ]]'
pq "$H1" ""; r; pq "$H2" red; r
chk "A3 new head H2, still red: one new item" '[ "$(grep -c "fix cap hit" <<<"$SEC")" = 1 ]'
setup "$W" 2; mkdir -p "$REVIEW_DIR"; : >"$REVIEW_DIR/pr-12-${H1:0:12}.ok"
pq "$H1" red; r
chk "A4 approved (.ok, also carried) past the cap: no item, no run" '[ -z "$SEC" ] && [[ $LOG != *start* && $OUT == *"approved; no alert"* ]]'
rm -f "$REVIEW_DIR"/*.ok; setup "$W" 2; pq "$H2" red true; r
chk "A5 protected OK on head (ok_head) past the cap: no item" '[ -z "$SEC" ] && [[ $LOG != *start* ]]'
rm -f "$REVIEW_DIR"/*.ok; setup "$W" 2; mkdir -p "$REVIEW_DIR"; : >"$REVIEW_DIR/pr-12-${H1:0:12}.ok"
pq "$H1" "ci: run-local-tests=fail"; r
chk "A6 approved + ci fix past the cap: one item (#2656)" '[ "$(grep -c "fix cap hit" <<<"$SEC")" = 1 ]'
rm -f "$T/sec.log"; r
chk "A7 same head, 2nd pass: no 2nd item" '[ -z "$SEC" ]'
# #3980: an OK with a newer changes send-back is stale: cap note
pc() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"%s","fix":"red","changes":%s}]' "$1" "$2" >"$T/prs/5"; }
rm -f "$REVIEW_DIR"/*.ok; setup "$W" 2; : >"$REVIEW_DIR/pr-12-${H1:0:12}.ok"; sql "update fixes set head='$H1'"
pc "$H1" true; r
chk "A8 .ok + newer changes past the cap: one item, no approved line" '[ "$(grep -c "fix cap hit" <<<"$SEC")" = 1 ] && [[ $OUT != *"approved; no alert"* ]]'
rm -f "$T/sec.log"; r
chk "A9 same head, 2nd pass: no 2nd item" '[ -z "$SEC" ]'
rm -f "$REVIEW_DIR"/*.ok; setup "$W" 2; : >"$REVIEW_DIR/pr-12-${H1:0:12}.ok"; sql "update fixes set head='$H1'"
pc "$H1" false; r
chk "A10 .ok + changes false past the cap: waits, no item" '[ -z "$SEC" ] && [[ $LOG != *start* && $OUT == *"approved; no alert"* ]]'
rm -f "$REVIEW_DIR"/*.ok
# #4490: OK + saved 'changes' review of this head: self-merge-pr
# refuses it, so the cap item comes; needs-main-review + OK waits
rv() { printf '[auto-review] %s (PR 12, head %s)\n' "$1" "${H1:0:7}" >"$REVIEW_DIR/pr-12-${H1:0:12}-t1.md"; }
setup "$W" 2; : >"$REVIEW_DIR/pr-12-${H1:0:12}.ok"; sql "update fixes set head='$H1'"
rv changes; pc "$H1" false; r
chk "A11 .ok + saved changes review past the cap: one item (#4490)" '[ "$(grep -c "fix cap hit" <<<"$SEC")" = 1 ] && [[ $OUT != *"approved; no alert"* ]]'
rm -f "$REVIEW_DIR"/*; setup "$W" 2; : >"$REVIEW_DIR/pr-12-${H1:0:12}.ok"; sql "update fixes set head='$H1'"
rv needs-main-review; pc "$H1" false; r
chk "A12 .ok + needs-main-review past the cap: waits, no item" '[ -z "$SEC" ] && [[ $LOG != *start* && $OUT == *"approved; no alert"* ]]'
rm -f "$REVIEW_DIR"/*
# #4767: capped + conflicting: a new head that still conflicts gets
# one new note (PR 3603 stayed silent 18 h); the same head gets none
setup "$W" 2; sql "update fixes set head='$H1'"; sql "insert into rebases(pr,n) values('u/pull/12',3)"
pq "$H1" conflict; r
chk "A13 conflict cap hit on H1: one item" '[ "$(grep -c "fix cap hit" <<<"$SEC")" = 1 ]'
rm -f "$T/sec.log"; : >"$T/log"; r
chk "A14 same conflicting head: no note, no item" '[ -z "$SEC" ] && [[ $LOG != *"act note"* ]]'
rm -f "$T/sec.log"; : >"$T/log"; pq "$H2" conflict; r
chk "A15 new head H2 still conflicts: one note, one item" '[ "$(grep -c "act note" <<<"$LOG")" = 1 ] && [ "$(grep -c "fix cap hit" <<<"$SEC")" = 1 ]'
rm -f "$T/sec.log"; : >"$T/log"; r
chk "A16 H2 again: no 2nd note" '[ -z "$SEC" ] && [[ $LOG != *"act note"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
