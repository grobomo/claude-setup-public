# shellcheck shell=bash
# Part 4 of test_route_cards_to_workers.sh, sourced by it (#1048): the whole file made
# the linter use 300+ MB. Same shell and variables; it sees
# each part alone, so SC2154 (unassigned variable) is off.
# shellcheck disable=SC2016,SC2034,SC2154
# #2187: own setup, so this part runs alone: 5 and 7 running, no P0 yet
reset; rm -f "$PP" "$SL" "$P0F"
cards "$(card 5 Queued 3 "$W")" "$(card 7 Queued 3 "$W")"; two; p0 9
# worker-ok added on 9 -> P0 mode on the next tick
cards "$(card 5 Now 3 "$W")" "$(card 7 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; : >"$T/log"; two
chk "Z24 worker-ok added: P0 mode (stop + hand out)" '[[ $LOG == *"stop claude2 5"* && $LOG == *"stop claude3 7"* && $LOG == *"start claude2 9"* ]]'
chk "Z25 P0 active: marker gone, no waits line" '[ ! -e "$PP" ] && [[ $OUT != *"waits for a startable card"* ]]'
# a p0-of-9 card with worker-ok also starts P0 mode
reset; rm -f "$PP" "$SL"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 '"P0"')" "$(card 8 Queued 0 "$(lab 9)")"; : >"$T/log"; p0 9; r
chk "Z26 p0-of-9 with worker-ok: P0 mode, not pending" '[[ $LOG == *"stop claude2 5"* && $OUT != *"waits"* ]] && [ ! -e "$SL" ]'
# secretary down: retried next tick, marker still there for the app
reset; rm -f "$PP" "$SL"; cards "$(card 9 Queued 0 '"P0","manager"')"; p0 9; : >"$T/sec-fails"; r
chk "Z27 secretary fails: marker kept, not queued" '[ -f "$PP" ] && [ ! -e "$SL" ] && [[ $OUT == *"retry next tick"* ]]'
rm -f "$T/sec-fails"; r
chk "Z28 next tick: queued" '[ "$(wc -l <"$SL")" = 1 ]'
r --dry-run; rm -f "$P0F"; r --dry-run
chk "Z29 dry-run leaves the marker alone" '[ -f "$PP" ]'
r
chk "Z30 P0 ended: marker gone" '[ ! -e "$PP" ]'
rm -f "$P0F" "$PP" "$SL" "$STATE_DIR/P0-stale"

# P (#399): the worker's last message is posted on its PR
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
L=$(printf 'y%.0s' $(seq 2000))
printf '{"result":"Done. ping @bob see https://evil.example/x `rm` <!-- ask: y --> %s"}' "$L" >"$T/out/5.out"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/5"; : >"$T/log"; r
PN=$(grep -c "^act prnote 5 7 " <<<"$LOG")
chk "PC1 run ends with a PR + last message -> one PR comment" '[ "$PN" = 1 ] && [[ $LOG == *"-> review"* || $(rows) == "5:claude2:review" ]]'
chk "PC2 comment: tagged DATA, no @, links, markers, backticks" '[[ $LOG == *"untrusted DATA"* && $LOG != *"@"* && $LOG != *"evil"* && $LOG != *"<!--"* && $LOG != *"\`"* && $LOG == *"ping bob"* ]]'
chk "PC3 comment capped" '[ "${#LOG}" -lt 1900 ]'
: >"$T/log"; r
chk "PC4 next tick (review row) posts nothing more" '[[ $LOG != *"prnote"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/5"; : >"$T/log"; r
chk "PC5 no last message -> no comment" '[[ $LOG != *"prnote"* && $(rows) == "5:claude2:review" ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
printf '{"result":"x"}' >"$T/out/5.out"; touch "$T/actfail-prnote"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/5"; : >"$T/log"; r
chk "PC6 comment refused -> routing goes on, row in review" '[ $RC = 0 ] && [ "$(rows)" = "5:claude2:review" ]'

# H: hinted cards go to exam-passed workers (#408, plan 6b)
reset; echo sudo >"$T/hint-5"
cards "$(card 5 Queued 1 "$W")" "$(card 6 Queued 3 "$W")"
ROUTE_WORKERS="claude5 claude2" r
chk "HX1 hinted card skips no-pass claude5, goes to pass claude2" '[[ $LOG == *"start claude2 5"* && $LOG == *"start claude5 6"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"
ROUTE_WORKERS="claude5" r
chk "HX2 only a no-pass worker: hinted card waits, no start" '[[ $OUT == *"#5: hinted (sudo)"* && $LOG != *start* && -z "$(rows)" ]]'
reset; cards "$(card 5 Queued 1 "$W")"; ROUTE_WORKERS="claude5" r
chk "HX3 no hint: no-pass worker may take the card" '[[ $LOG == *"start claude5 5"* ]]'
reset; echo fail >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"; ROUTE_WORKERS="claude5" r
chk "HX4 hint lookup fails: fail closed, card waits" '[[ $LOG != *start* ]]'
reset; cards "$(card 5 Queued 1 "$W")"; ROUTE_HINT_CMD=/nonexistent/x ROUTE_WORKERS="claude5" r
chk "HX4b hint command missing: fail closed, card waits" '[[ $LOG != *start* && $OUT == *"hinted (unknown)"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"; r
chk "HX5 pass worker: no hint lookup at all, starts" '[[ $LOG == *"start claude2 5"* && $LOG != *"hint --hint"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"
printf 's\t2\tclaude5\tpass=yes\t5s\tx\n' >>"$EXAM/results/results.tsv"; ROUTE_WORKERS="claude5" r
chk "HX6 a pass row for claude5: hinted card starts" '[[ $LOG == *"start claude5 5"* ]]'
printf 's\t3\tclaude5\tpass=no\t5s\tx\n' >>"$EXAM/results/results.tsv"; reset; echo sudo >"$T/hint-5"
cards "$(card 5 Queued 1 "$W")"; ROUTE_WORKERS="claude5" r
chk "HX7 its LAST row is a fail: no pass again" '[[ $LOG != *start* ]]'
sed -i '/claude5/d' "$EXAM/results/results.tsv"
# review order: the hinted PR is graded first although its card is later
revrows() { # review rows for cards 5 and 9 (one open PR each)
  reset; cards "$(card 5 Now 3 "$W")" "$(card 9 Now 3 "$W")"; r
  sql "insert into routes(card,worker,started,pid,state,pr,st,miss) values(5,'claude2',1,0,'review','u12',0,0)"
  sql "insert into routes(card,worker,started,pid,state,pr,st,miss) values(9,'claude2',1,0,'review','u19',0,0)"
  printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1"}]' >"$T/prs/5"
  printf '[{"number":19,"state":"OPEN","url":"u19","head":"h2"}]' >"$T/prs/9"; : >"$T/log"; }
revrows; echo "sensitive: sudo" >"$T/out/9.hint"; r
chk "HX8 hinted PR 19 reviewed before PR 12" '[ "$(grep "^review" "$T/log" | tr "\n" ,)" = "review 19,review 12," ]'
revrows; r
chk "HX9 no hint file: card order" '[ "$(grep "^review" "$T/log" | tr "\n" ,)" = "review 12,review 19," ]'

# W: wake the owner when a step finishes (#437)
wk() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join(str(r[0]) for r in c.execute("select card from wakes")))' "$T/routes.db"; }
review ""; rm -f "$T/held"; r
chk "W1 no held item -> no wake run" '[[ $LOG != *"--wake"* ]] && [ "$(rows)" = "5:claude2:review" ]'
review ""; echo 5 >"$T/held"; r
chk "W2 held run item, green PR -> wake run at once (same tick)" '[[ $LOG == *"start claude2 5 --wake u12"* ]] && [ "$(rows)" = "5:claude2:running" ] && [ "$(wk)" = 5 ]'
chk "W3 wake run: card to Now + status line" '[[ $LOG == *"act now 5 claude2"* && $LOG == *"act status 5 claude2"* ]]'
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "W4 wake run ends, PR open -> back to review, no second wake < 10 min" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *"--wake"* ]]'
r
chk "W4b next tick, still held, < 10 min -> no second wake (gap)" '[[ $LOG != *"--wake"* ]] && [ "$(rows)" = "5:claude2:review" ]'
sql "update wakes set last=last-700"; : >"$T/log"; r
chk "W5 10 min later, still held -> wake again" '[[ $LOG == *"--wake u12"* ]]'
review ""; echo 9 >"$T/held"; r
chk "W6 item held for another card -> no wake" '[[ $LOG != *"--wake"* ]]'
review ""; echo 5 >"$T/held"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "W7 limits high -> no wake, no row change" '[[ $OUT == *"not waking now"* && $LOG != *"--wake"* ]] && [ -z "$(wk)" ]'
review ""; echo 5 >"$T/held"; : >"$T/stop-mid"; r; rm -f "$T/stop-mid" "$T/state/STOP-ALL"
chk "W8 STOP-ALL mid-run -> no wake" '[[ $LOG != *"--wake"* ]] && [ -z "$(wk)" ]'
review ""; echo 5 >"$T/held"; r --dry-run
chk "W9 dry-run -> would start, nothing done" '[[ $OUT == *"would start a wake run"* ]] && [[ $LOG != *"start "* ]] && [ -z "$(wk)" ] && [ "$(rows)" = "5:claude2:review" ]'
review ""; echo 5 >"$T/held"; touch "$T/start-fails"; r; rm -f "$T/start-fails"
chk "W10 wake start fails -> row stays review" '[[ $OUT == *"wake start failed"* ]] && [ "$(rows)" = "5:claude2:review" ]'
review "ci: build"; echo 5 >"$T/held"; r
chk "W11 red PR: the fix run wins, not a wake" '[[ $LOG == *"--fix u12"* && $LOG != *"--wake"* ]]'
review ""; echo 5 >"$T/held"; sql "insert into routes(card,worker,state,started,pid,pr) values(9,'claude2','running',1,0,'')"; r
chk "W12 worker busy on another card -> no 2nd process" '[[ $OUT == *"worker busy"* && $LOG != *"--wake"* ]]'
rm -f "$T/held"

# S: #556 P0 auto-split (plan p0-all-hands.md "P0 v2" step 5)
three() { ROUTE_P0_SPLIT=${SPLIT:-on} ROUTE_WORKERS="claude2 claude3 claude4" r "$@"; }
splitout() { python3 -I -c 'import json,sys
json.dump({"result": sys.argv[1]}, open(sys.argv[2], "w"))' "$1" "$T/out/split-9.out"; }
nsplit() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s"%r for r in c.execute("select worker,state from splits order by id")))' "$T/routes.db"; }
J='```json'
P9() { cards "$(card 9 Queued 0 "$W")" "$@"; }
reset; rm -f "$P0F" "$T"/out/split-9.out; P9; : >"$T/log"; p0 9; three
# #3497: k comes from SPLIT_SPARE, not a hard-coded 5.
SPARE=$(python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import worker_card; print(worker_card.SPLIT_SPARE)' "$(dirname "$S")")
K1=$((1 + SPARE))
chk "SP1 P0 active, 2 workers idle: split run for the first idle one, k=1+SPLIT_SPARE (decision 0241) (#1593)" '[[ $LOG == *"start claude3 --split 9 $K1"* && $LOG == *"start claude2 9"* ]] && [ "$(nsplit)" = "claude3:running" ]'
chk "SP2 own key: no routes row, no branch/PR/fail row for it" '[ "$(rows)" = "9:claude2:running" ]'
: >"$T/log"; three
chk "SP3 next tick: one at a time, claude3 stays busy" '[[ $LOG != *"--split"* && $OUT == *"split #9 claude3: running"* ]] && [[ $OUT != *"claude3: idle"* ]]'
splitout "Two parts.
$J
{\"cards\": [{\"title\": \"Part A\", \"body\": \"Plan: do A. see https://x.example/y @bob\"}, {\"title\": \"part a\", \"body\": \"dup\"}, {\"title\": \"Part B (part of #9)\", \"body\": \"no prefix\"}, {\"title\": \"Part C\", \"body\": \"Plan: third\"}]}
\`\`\`"
rm -rf "$T/proc/79"; : >"$T/log"; three
chk "SP4 run ended: cards from the JSON block, claude identity, p0-of-9 label only (#1490: no worker-ok)" '[[ $LOG == *"board [add] [Queued] [Part A (part of #9)] [Plan: do A. see [link removed] bob] [--label] [p0-of-9]"* && $LOG != *"[Part A (part of #9)] "*"[worker-ok]"* ]]'
chk "SP5 duplicate title dropped, missing Plan: prefixed, 3 of k=6 written" '[[ $LOG == *"[Part B (part of #9)] [Plan: no prefix]"* && $LOG == *"Part C"* && $LOG != *"[dup]"* ]] && [ "$(grep -c "^board" "$T/log")" = 3 ]'
chk "SP6 no note on the P0 card (#2066), row done, no second run in the same tick" '[[ $LOG != *"act note 9 claude3 split this P0 into"* ]] && [ "$(nsplit)" = "claude3:done" ] && [[ $LOG != *"--split"* ]]'
rm -f "$T/out/split-9.out"
# #1593: the cap counts cards written per hour (6), any P0 key
reset; rm -f "$P0F" "$T"/out/split-9.out; P9; p0 9; three
sql "insert into splits(key,card,worker,started,pid,st,k,state) select key,card,worker,started,0,0,1,'done' from splits"
sql "insert into splits(key,card,worker,started,pid,st,k,state) select key,card,worker,started,0,0,1,'done' from splits limit 1"
sql "update splits set state='done', made=2"; : >"$T/log"; three
chk "SP7 6 cards written this hour (#1593): no run" '[[ $LOG != *"--split"* && $OUT == *"card cap reached (6 per 3600s)"* ]]'
# cap freed (rows deleted): a run starts again
sql "delete from splits"; sql "delete from routes"; : >"$T/log"; p0 9 "$(( $(date +%s) - 60 ))"; three
chk "SP8 a new P0 key: split allowed again" '[[ $LOG == *"--split 9"* ]]'
# off switch
reset; rm -f "$P0F"; P9; p0 9; : >"$T/log"; SPLIT=off three
chk "SP9 ROUTE_P0_SPLIT=off: no split run" '[[ $LOG != *"--split"* && $LOG == *"start claude2 9"* ]]'
# never while pending
reset; cards "$(card 9 Queued 0 '"P0","manager"')" "$(card 5 Queued 3 "$W")"; p0 9; : >"$T/log"; three
chk "SP10 P0 pending (no worker-ok): no split" '[[ $LOG != *"--split"* ]]'
rm -f "$STATE_DIR/P0-pending"
# no P0 at all
reset; rm -f "$P0F"; P9; : >"$T/log"; three
chk "SP11 no P0: no split" '[[ $LOG != *"--split"* ]]'
# open p0-of-9 cards fill the workers: no split
reset; P9 "$(card 20 Queued 1 "$(lab 9)")" "$(card 21 Queued 1 "$(lab 9)")" "$(card 22 Queued 1 "$(lab 9)")"; p0 9; : >"$T/log"; three
chk "SP12 startable queued p0-of-9 cards >= idle workers (all idle): no split" '[[ $LOG != *"--split"* ]]'
# #1593: k = standby + 5 - startable Queued: 1 standby, 0 startable -> k=6
reset; P9 "$(card 20 Queued 1 "$(lab 9)")" "$(card 21 Now 1 "$(lab 9)")"; p0 9; : >"$T/log"; three
chk "SP13 1 standby, 0 startable: k=1+SPLIT_SPARE" '[[ $LOG == *"--split 9 $K1"* ]]'
# limits high / STOP-ONE / dry-run
reset; P9; p0 9; echo "$(date +%s),85,10,0" >"$T/limits.csv"; : >"$T/log"; three
chk "SP14 limits high: no split" '[[ $LOG != *"--split"* ]]'
reset; P9; p0 9; : >"$T/log"; three --dry-run
chk "SP15 dry-run: says it, starts nothing, no row" '[[ $OUT == *"split #9: claude3 standby"* && $LOG != *"start"* ]] && [ -z "$(nsplit)" ]'
reset; P9; p0 9; touch "$T/split-start-fails"; : >"$T/log"; three; rm -f "$T/split-start-fails"
chk "SP16 split start fails: row failed, no failure count on card 9" '[ "$(nsplit)" = "claude3:failed" ] && [ "$(rows)" = "9:claude2:running" ]'
# bad answers
reset; P9; p0 9; three; rm -rf "$T/proc/79"; splitout "no block here"; : >"$T/log"; three
chk "SP17 no JSON block: no cards, no flag, row done" '[[ $LOG != *"board"* && $OUT == *"no usable JSON block"* ]] && [ "$(nsplit)" = "claude3:done" ]'
reset; P9; p0 9; three; rm -rf "$T/proc/79"; splitout "x
$J
{\"cards\": \"nope\"}
\`\`\`"; : >"$T/log"; three
chk "SP18 cards not a list: no cards" '[[ $LOG != *"board"* ]]'
reset; P9; p0 9; three; rm -rf "$T/proc/79"; splitout "FLAG: cannot read the card"; : >"$T/log"; three
chk "SP19 worker FLAG: saved as a flag, no cards" '[[ $LOG != *"board"* ]] && grep -q "cannot read the card" "$SF"'
reset; P9; p0 9; three; rm -rf "$T/proc/79"
splitout "x
$J
{\"cards\": [{\"title\": \"Same\", \"body\": \"Plan: a\"}]}
\`\`\`"; P9 "$(printf '{"number":30,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":[%s],"title":"same (part of #9)"}' "$(lab 9)")"; : >"$T/log"; three
chk "SP20 same title as an open card: dropped" '[[ $LOG != *"board"* ]]'
reset; P9; p0 9; three; rm -rf "$T/proc/79"
splitout "x
$J
{\"cards\": [{\"title\": \"A\", \"body\": \"Plan: a\"}]}
\`\`\`"; touch "$T/board-fails"; : >"$T/log"; three; rm -f "$T/board-fails"
chk "SP21 board add fails: warning, routing goes on, not retried" '[[ $OUT == *"card not created"* ]] && [ $RC = 0 ] && [ "$(nsplit)" = "claude3:done" ]'
# P0 ends while a split runs: stopped; stop-all stops it too
reset; P9; p0 9; three; rm -f "$P0F"; : >"$T/log"; three
chk "SP22 P0 ended: running split stopped" '[[ $LOG == *"stop claude3 split-9 79 888"* ]] && [ "$(nsplit)" = "claude3:stopped" ]'
reset; P9; p0 9; three; : >"$T/log"; three --stop-all
chk "SP23 --stop-all stops the split run" '[[ $LOG == *"stop claude3 split-9 79 888"* ]]'
reset; P9; p0 9; three; : >"$T/log"; r --stop-one claude4
chk "SP24 --stop-one other worker: split run kept" '[[ $LOG != *"split-9"* ]]'
rm -f "$P0F" "$SF"

# N: #554 P0 notice files (plan p0-all-hands.md P0 v2 step 1)
NB=$STATE_DIR/P0-notice; NF() { echo "$T/home/$1/.local/state/claude-setup/p0-notice"; }
notice() { # WORKER KEY: a notice as the router leaves it
  mkdir -p "$NB" "$(dirname "$(NF "$1")")"; echo "$2" >"$NB/$1"; echo '{"text":"x"}' >"$(NF "$1")"; }
nj() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["card"],d["p0"],d["text"][:12])' "$(NF "$1")"; }
nclean() { rm -rf "$NB" "${T:?}/home" "$P0F" "${T:?}/aw-fail-clear"; }
# no notice anywhere: routing makes no as-worker call (inert)
nclean; reset; cards "$(card 5 Queued 3 "$W")"; r; r
chk "N1 no notices: no as-worker call" '[[ $LOG != *"aw "* ]]'
# P0 stop: notice is written (clear made to fail so the file stays)
nclean; reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 "$W")"; : >"$T/log"; touch "$T/aw-fail-clear"; p0 9 100; r
chk "N2 P0 stop writes notice: card, key, text" '[[ "$(nj claude2)" == "9 9 100 P0 #9: commi" ]] && [ -f "$NB/claude2" ] && [[ $LOG == *"aw claude2 p0-notice-write"* ]]'
chk "N2b the stop itself is not blocked by it" '[[ $LOG == *"stop claude2 5"* ]]'
chk "N2c failed clear: marker kept, warning" '[ -f "$NB/claude2" ] && [[ $OUT == *"not cleared"* ]]'
# next tick, same P0: worker now starts the P0 card; the notice goes
rm -f "$T/aw-fail-clear"; : >"$T/log"; cards "$(card 9 Queued 0 "$W")"; r
chk "N3 same P0, worker now on the P0 card: cleared" '[ ! -e "$NB/claude2" ] && [ ! -e "$(NF claude2)" ]'
# P0 ended (no P0 file): cleared; the .shown copy goes too
nclean; reset; cards "$(card 5 Queued 3 "$W")"; notice claude2 "9 100"; touch "$(NF claude2).shown"; : >"$T/log"; r
chk "N4 P0 ended: notice and shown copy removed" '[ ! -e "$NB/claude2" ] && [ ! -e "$(NF claude2)" ] && [ ! -e "$(NF claude2).shown" ]'
# P0 moved to another card/time: stale key cleared
nclean; reset; cards "$(card 9 Queued 0 "$W")" "$(card 8 Queued 0 "$W")"; notice claude3 "9 100"; p0 8 200; : >"$T/log"; two
chk "N5 another P0 key: stale notice cleared" '[ ! -e "$NB/claude3" ] && [ ! -e "$(NF claude3)" ]'
# P0 pending (no worker-ok): no P0 mode, notice cleared
nclean; reset; cards "$(card 9 Queued 0 '"P0","manager"')"; notice claude2 "9 100"; p0 9 100; : >"$T/log"; r
chk "N6 P0 pending: notice cleared" '[ ! -e "$NB/claude2" ] && [ ! -e "$(NF claude2)" ]'
# same P0; a worker whose card is p0-of-9 loses its notice, one on another card keeps it
nclean; reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"; two
cards "$(card 5 Now 3 "$(lab 9)")" "$(card 6 Now 3 "$W")" "$(card 9 Queued 0 '"P0"')"
notice claude2 "9 100"; notice claude3 "9 100"; p0 9 100; : >"$T/log"
ROUTE_WORKERS="claude2 claude3" python3 -I "$S" --dry-run >/dev/null 2>&1
chk "N7a dry-run sweep touches nothing" '[ -f "$NB/claude2" ] && [ -f "$NB/claude3" ]'
cards "$(card 5 Now 3 "$(lab 9)")" "$(card 6 Now 3 "$W")" "$(card 9 Now 0 "$W")"
two
chk "N7 card has p0-of-9: its worker's notice cleared" '[ ! -e "$NB/claude2" ]'
# launch clears: idle worker with a same-key notice gets the P0 card
nclean; reset; cards "$(card 9 Queued 0 "$W")"; notice claude2 "9 100"; p0 9 100; : >"$T/log"; r
chk "N8 launch clears the notice first" '[[ $LOG == *"aw claude2 p0-notice-clear"*"start claude2 9"* ]]'
# --stop-all clears every notice
nclean; reset; cards "$(card 5 Queued 3 "$W")"; notice claude3 "9 100"; : >"$T/log"; r --stop-all
chk "N9 --stop-all clears notices" '[ ! -e "$NB/claude3" ] && [ ! -e "$(NF claude3)" ]'
# dry-run touches nothing
nclean; reset; cards "$(card 5 Queued 3 "$W")"; notice claude3 "9 100"; : >"$T/log"; r --dry-run
chk "N10 dry-run: notice stays, no as-worker call" '[ -f "$NB/claude3" ] && [[ $LOG != *"aw "* ]]'
nclean

# PG: #555 P0 grace stop and standby (plan p0-all-hands.md P0 v2 steps 2, 4)
GF=$STATE_DIR/P0-grace/claude2
gracej() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["card"],d["until"]-d["started"]>0)' "$GF"; }
gpast() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));d["until"]=1;json.dump(d,open(sys.argv[1],"w"))' "$GF"; }
g60() { ROUTE_P0_GRACE_S=60 r "$@"; }
# claude2 runs 5; P0 9 starts: notice + grace file, no stop yet
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; : >"$T/log"; p0 9 100; g60
chk "PG1 P0 stop pass: notice + grace file, not stopped yet" '[[ $LOG == *"aw claude2 p0-notice-write"* && $LOG != *"stop claude2"* && $LOG != *"save "* && $OUT == *"P0 grace, 6"*" s left"* ]] && [ "$(gracej)" = "5 True" ] && [ "$(rows)" = "5:claude2:running" ]'
: >"$T/log"; g60
chk "PG2 still in grace: no 2nd notice, no stop" '[[ $LOG != *"p0-notice-write"* && $LOG != *"stop claude2"* ]] && [ -f "$GF" ]'
# the worker obeys: its run ends in the grace -> Queued, no failure, no flag
rm -rf "$T/proc/45"; : >"$T/log"; g60
chk "PG3 run ended in grace: Queued, no failure, grace file gone" '[[ $OUT == *"ended in its P0 grace -> Queued, no failure"* && $LOG == *"act move 5 Queued"* && $OUT != *"ended with no PR"* ]] && [ "$(nfail)" = 0 ] && [ ! -e "$GF" ]'
chk "PG3b same tick: the freed worker gets the P0 card" '[[ $LOG == *"start claude2 9"* ]]'
# deadline passed and still running -> saved, stopped, Queued
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9 100; g60; gpast; : >"$T/log"; g60
chk "PG4 after the grace: saved, stopped, Queued, file gone" '[[ $LOG == *"save claude2 5"* && $LOG == *"stop claude2 5"* && $LOG == *"act move 5 Queued"* ]] && [ ! -e "$GF" ]'
# a grace file of an older run (other start time) does not excuse an end
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; mkdir -p "$STATE_DIR/P0-grace"; echo '{"card":5,"started":1,"until":9999999999}' >"$GF"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "PG5 grace file of another run: normal failure, stale file swept" '[[ $OUT == *"ended with no PR (failure 1)"* ]] && [ "$(nfail)" = 1 ] && [ ! -e "$GF" ]'
# dry-run writes no grace file
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9 100; : >"$T/log"; g60 --dry-run
chk "PG6 dry-run: grace said, nothing written" '[[ $OUT == *"P0 grace"* && -z $LOG ]] && [ ! -e "$GF" ]'
# P0 ends during the grace: not stopped; a later end still counts as P0 stop
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9 100; g60; rm -f "$P0F"; : >"$T/log"; g60
chk "PG7 P0 ended in grace: not stopped, grace kept" '[[ $LOG != *"stop claude2"* ]] && [ -f "$GF" ]'
rm -rf "$T/proc/45"; : >"$T/log"; g60
chk "PG7b its run then ends: no failure" '[[ $OUT == *"ended in its P0 grace"* ]] && [ "$(nfail)" = 0 ]'
nclean; rm -rf "$STATE_DIR/P0-grace"
