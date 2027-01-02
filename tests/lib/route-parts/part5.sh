# shellcheck shell=bash
# Part 5 of test_route_cards_to_workers.sh, sourced by it (#1048): the whole file made
# the linter use 300+ MB. Same shell and variables; it sees
# each part alone, so SC2154 (unassigned variable) is off.
# shellcheck disable=SC2016,SC2034,SC2154
# standby: heartbeat p0-standby, never starved
reset; rm -f "$HB" "$STATE_DIR/starved-seen.json"; cards "$(card 9 Now 0 "$W")"; p0 9; STARVE_MIN=0 r
starvedv() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["starved"])' "$HB"; }
chk "PG8 P0, no P0 card free: heartbeat p0-standby, not starved" '[ "$(hb)" = "p0-standby " ] && [ "$(starvedv)" = "[]" ]'
rm -f "$P0F"; STARVE_MIN=0 r
chk "PG8b same worker, no P0: no-cards and starved (control)" '[ "$(hb)" = "no-cards " ] && [[ $(starvedv) == *claude2* ]]'
# fix runs: only on P0 cards while P0 is active
review "ci: build"; cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 "$W")"; p0 9; r
chk "PG9 P0 active: fix run (red checks) on a non-P0 PR held, decision 0126" '[[ $OUT == *"held until P0 #9 ends"* && $LOG != *"--fix"* ]]'
review "ci: build"; cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9; r
chk "PG9b P0 active, a P0 card free: P0 card first, non-P0 fix held (#1507)" '[[ $LOG == *"start claude2 9"* && $LOG != *"--fix"* ]]'
sql "delete from routes where card=9"; rm -rf "$T/proc"/*
cards "$(card 5 Now 3 "$(lab 9)")" "$(card 9 Now 0 "$W")"; : >"$T/log"; r
chk "PG10 P0 active: fix run on a p0-of-9 PR starts" '[[ $LOG == *"start claude2 5 --fix u12"* ]]'
# P0 pending (9 has no worker-ok): fix runs as usual
review "ci: build"; cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 '"P0","manager"')"; p0 9; r
chk "PG11 P0 pending: fix run not held" '[[ $LOG == *"start claude2 5 --fix u12"* ]]'
rm -f "$STATE_DIR/P0-pending"
# wake runs: held too
review ""; echo 5 >"$T/held"; cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 "$W")"; p0 9; r
chk "PG12 P0 active: wake run on a non-P0 card held" '[[ $OUT == *"wake held until P0 #9 ends"* && $LOG != *"--wake"* ]]'
rm -f "$T/held"
# open-PR cap counts only P0 PRs
review ""; cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9; ROUTE_MAX_OPEN_PRS=1 r
chk "PG13 cap 1, one non-P0 PR in review: still gets the P0 card" '[[ $LOG == *"start claude2 9"* ]]'
review ""; cards "$(card 5 Now 3 "$(lab 9)")" "$(card 9 Queued 0 "$W")"; p0 9; ROUTE_MAX_OPEN_PRS=1 r
chk "PG14 cap 1, its PR is a P0 PR: cap holds" '[[ $LOG != *"start claude2 9"* && $OUT == *"cap 1"* ]]'
rm -f "$P0F" "$STATE_DIR/P0-pending"

# #542: sort key (prio, saved rank, not pin, number): the order the
# user dragged only reorders inside one priority; priority wins
reset; cards "$(card 41 Queued 2 "$W")" "$(card 42 Queued 2 "$W")" "$(card 43 Queued 2 "$W")" "$(card 44 Queued 2 "$W")"
echo '[43, 42]' >"$STATE_DIR/queue-order.json"
ROUTE_WORKERS="claude2 claude3 claude4" r
chk "QO1 same priority: saved 43, 42 first, then 41" '[[ $LOG == *"start claude2 43"* && $LOG == *"start claude3 42"* && $LOG == *"start claude4 41"* ]]'
reset; echo 'not json' >"$STATE_DIR/queue-order.json"; cards "$(card 41 Queued 1 "$W")" "$(card 42 Queued 3 "$W")"; r
chk "QO2 damaged order file: normal priority order" '[[ $LOG == *"start claude2 41"* ]]'
reset; echo '[42, 43]' >"$STATE_DIR/queue-order.json"; cards "$(card 42 Queued 3 "$W")" "$(card 43 Queued 3 "$W")" "$(card 45 Queued 0 "$W")"
ROUTE_WORKERS="claude2 claude3 claude4" r
chk "QO3 P0 not in the saved list beats saved P3 cards" '[[ $LOG == *"start claude2 45"* && $LOG == *"start claude3 42"* && $LOG == *"start claude4 43"* ]]'
# the router must survive a missing queue_order module (old sort + stderr note)
reset; echo '[43, 42]' >"$STATE_DIR/queue-order.json"; cards "$(card 42 Queued 3 "$W")" "$(card 43 Queued 3 "$W")" "$(card 45 Queued 0 "$W")"
mkdir -p "$T/nomod/tools"; cp "$S" "$T/nomod/tools/route-cards-to-workers"; S0=$S; S=$T/nomod/tools/route-cards-to-workers; cp "$(dirname "$S0")/worker_card.py" "$(dirname "$S0")/part_of.py" "$(dirname "$S0")/flag_retry.py" "$(dirname "$S0")/giveback.py" "$(dirname "$S0")/atomic_write.py" "$(dirname "$S0")/plan_files.py" "$(dirname "$S0")/tail_error.py" "$(dirname "$S0")/reddit_hold.py" "$(dirname "$S0")/ci_state.py" "$(dirname "$S0")/planner_why.py" "$(dirname "$S0")/blocker_prio.py" "$(dirname "$S0")/../modules/runner/handoff_schema.py" "$T/nomod/tools/"
ROUTE_WORKERS="claude2 claude3 claude4" r
S=$S0
chk "QO4 queue_order missing: router runs, old order (45, 42, 43), stderr note" '[[ $LOG == *"start claude2 45"* && $LOG == *"start claude3 42"* && $LOG == *"start claude4 43"* && $OUT == *"queue_order unavailable"* ]]'
rm -f "$STATE_DIR/queue-order.json"

# #597: P0 auto-release: all sub-cards Verify/Done -> normal routing + one alert
pclean() { rm -f "$P0F" "$PA" "$SL" "$STATE_DIR/p0-standby-seen.json" "$STATE_DIR/P0-pending"; }
pclean; reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Now 0 '"P0"')" "$(card 8 Verify 0 "$(lab 9)")" "$(card 6 Done 0 "$(lab 9)" CLOSED)"
: >"$T/log"; p0 9; two
chk "R1 all sub-cards Verify/Done: no stop, normal card starts" '[[ $LOG != *"stop "* && $LOG == *"start claude3 7"* ]]'
chk "R2 one P0 alert queued" '[ "$(grep -c "add-local p0 P0 #9: all sub-cards done" "$SL")" = 1 ] && [ -f "$PA" ]'
two
chk "R3 next tick: alert not repeated" '[ "$(wc -l <"$SL")" = 1 ]'
# one sub-card still Queued: P0 mode, no alert
pclean; reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 '"P0"')" "$(card 8 Verify 0 "$(lab 9)")" "$(card 10 Queued 0 "$(lab 9)")"
: >"$T/log"; p0 9; two
chk "R4 a sub-card Queued: P0 mode (stop), no alert" '[[ $LOG == *"stop claude2 5"* ]] && [ ! -e "$SL" ] && [ ! -e "$PA" ]'
# a sub-card Now: still P0
pclean; reset; cards "$(card 9 Now 0 '"P0"')" "$(card 8 Now 0 "$(lab 9)")" "$(card 7 Queued 3 "$W")"; p0 9; : >"$T/log"; two
chk "R5 a sub-card Now: p0-standby for the idle one, no alert" '[[ $OUT == *"p0-standby"* ]] && [ ! -e "$SL" ]'
# no sub-cards at all: not over
pclean; reset; cards "$(card 9 Now 0 "$W")" "$(card 7 Queued 3 "$W")"; p0 9; : >"$T/log"; two
chk "R6 no sub-cards: not released" '[[ $LOG != *"start claude2 7"* ]] && [ ! -e "$SL" ]'
# a P0 PR still in review: not over
pclean; reset; cards "$(card 8 Queued 0 "$(lab 9)")" "$(card 9 Now 0 "$W,\"P0\"")"; p0 9; r
cards "$(card 8 Verify 0 "$(lab 9)")" "$(card 9 Now 0 '"P0"')" "$(card 7 Queued 3 "$W")"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/8"; : >"$T/log"; two
chk "R7 P0 PR open (route row review): not released" '[ ! -e "$SL" ] && [[ $LOG != *"start claude3 7"* ]]'
# dry-run: said, nothing written
pclean; reset; cards "$(card 9 Now 0 '"P0"')" "$(card 8 Verify 0 "$(lab 9)")" "$(card 7 Queued 3 "$W")"; p0 9; : >"$T/log"; ROUTE_WORKERS="claude2 claude3" r --dry-run
chk "R8 dry-run: alert said, not queued, no marker" '[[ $OUT == *"all sub-cards done -> alert"* ]] && [ ! -e "$SL" ] && [ ! -e "$PA" ]'
# secretary down: retried
pclean; reset; cards "$(card 9 Now 0 '"P0"')" "$(card 8 Verify 0 "$(lab 9)")"; p0 9; : >"$T/sec-fails"; two
chk "R9 secretary fails: no marker" '[ ! -e "$PA" ] && [[ $OUT == *"alert not queued"* ]]'
rm -f "$T/sec-fails"; two
chk "R10 next tick: alert queued" '[ "$(wc -l <"$SL")" = 1 ]'
# p0-standby for STARVE_MIN raises the alert (once)
pclean; reset; cards "$(card 9 Now 0 "$W")" "$(card 7 Queued 3 "$W")"; p0 9; STARVE_MIN=1 two
chk "R11 standby, clock just started: no alert" '[ ! -e "$SL" ]'
echo "{\"claude3\": $(( $(date +%s) - 120 ))}" >"$STATE_DIR/p0-standby-seen.json"; STARVE_MIN=1 two
chk "R12 standby for STARVE_MIN: one alert" '[ "$(grep -c "workers idle in p0-standby" "$SL")" = 1 ]'
STARVE_MIN=1 two
chk "R13 not repeated" '[ "$(wc -l <"$SL")" = 1 ]'
pclean; rm -f "$P0F"

# #655: a parent card with open "(part of #N)" sub-cards is not routed
reset; cards "$(tcard 636 Queued 0 "$W" OPEN "Research parent")" "$(tcard 638 Queued 2 "$W" OPEN "Phase C (part of #636)")"; r
chk "SP1 parent with an open sub-card is skipped and logged (#655)" '[[ $OUT == *"#636 skipped: parent of open sub-cards (#638)"* ]] && [[ $LOG != *"start claude2 636"* ]]'
chk "SP2 the sub-card itself still routes" '[[ $LOG == *"start claude2 638"* ]]'
reset; cards "$(tcard 636 Queued 0 "$W" OPEN "Research parent")" "$(tcard 638 Done 2 "$W" CLOSED "Phase C (part of #636)")"; r
chk "SP3 all sub-cards closed: parent routes again" '[[ $LOG == *"start claude2 636"* ]] && [[ $OUT != *"parent of open"* ]]'
reset; cards "$(tcard 63 Queued 0 "$W" OPEN "Other parent")" "$(tcard 638 Queued 2 "$W" OPEN "Phase C (part of #636)")"; r
chk "SP4 exact match: a sub-card of #636 does not hold #63" '[[ $LOG == *"start claude2 63"* ]] && [[ $OUT != *"#63 skipped"* ]]'
reset; cards "$(tcard 6 Queued 0 "$W" OPEN "Parent")" "$(tcard 9 Now 2 "" OPEN "x (part of #66)")" "$(tcard 8 Queued 3 "$W" OPEN "no title marker #6")"; r
chk "SP5 a longer number or a bare #6 in a title does not hold #6" '[[ $LOG == *"start claude2 6"* ]]'

# #660: admission control, shadow mode: a row per tick, no change to starts
reset; rm -f "$STATE_DIR/router-history.jsonl"; cards "$(card 61 Queued 3 "$W")"; r
chk "AD1 a tick logs one admission-shadow row" '[[ $(grep -c "\"kind\": \"admission-shadow\"" "$STATE_DIR/router-history.jsonl") == 1 ]]'
chk "AD2 shadow mode: the card still starts" '[[ $LOG == *"start claude2 61"* ]]'
reset; rm -f "$STATE_DIR/router-history.jsonl"; ROUTE_MAX_RUNNING=2 r
chk "AD3 pinned ROUTE_MAX_RUNNING=2 is logged as mode 2" 'grep -q "\"mode\": 2" "$STATE_DIR/router-history.jsonl"'
reset; rm -f "$STATE_DIR/router-history.jsonl"; ROUTE_ADMISSION_STATE=/proc/nope/x ROUTE_HISTORY=/proc/nope/h r
chk "AD4 unwritable history: tick still ends normally" '[[ $OUT != *Traceback* ]]'

# #756: an idle worker with no exam pass sits the exam on its own
cat >"$T/bin/exam" <<'XEOF'
#!/bin/bash
echo "exam $EXAM_WORKER $*" >>"$RT/log"
sleep "${EXAM_FAKE_SLEEP:-0}"
exit 0
XEOF
chmod +x "$T/bin/exam"
export ROUTE_EXAM_CMD=$T/bin/exam
ex() { rm -rf "$STATE_DIR/exam-auto"; rm -f "$T/exam/results/results.tsv"
  for w in claude2 claude3 claude4; do
    printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
  printf '{"workers":["claude2","claude5"]}' >/dev/null
  export ROUTE_WORKERS="claude2 claude5 claude6"; }
exr() { ROUTE_EXAM_AUTO=on r "$@"; sleep 0.5; LOG=$(cat "$T/log"); }
exrow() { printf '%s\t231\t%s\tpass=%s\t9s\tx\n' "$1" "$2" "$3" >>"$EXAM/results/results.tsv"; }
hbexam() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["exam_running"])' "$STATE_DIR/router-heartbeat.json"; }
export ROUTE_HEARTBEAT=$STATE_DIR/router-heartbeat.json
now_stamp() { date -d "$1" +%Y%m%d-%H%M%S; }
hbst() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["workers"][sys.argv[2]]["state"])' "$STATE_DIR/router-heartbeat.json" "$1"; }

reset; ex; cards "$(card 5 Queued 3 "$W")"; EXAM_FAKE_SLEEP=3 exr
chk "EX1 no row: exam starts for the first unexamined worker" '[[ $LOG == *"exam claude5 231-aborted-run"* ]] && [[ $OUT == *"claude5: no exam pass; exam 231-aborted-run starts"* ]]'
chk "EX2 only one exam at a time (claude6 waits)" '[ "$(grep -c "^exam " "$T/log")" = 1 ]'
chk "EX3 heartbeat names the running exam" '[ "$(hbexam)" = claude5 ]'
reset; cards "$(card 5 Queued 3 "$W")"; EXAM_FAKE_SLEEP=3 exr
chk "EX4 next tick: no second start while it runs" '[[ $OUT == *"claude5: exam running"* ]] && [[ $LOG != *"exam claude"* ]]'
sleep 3.5
reset; ex; for w in claude5 claude6; do exrow s "$w" yes; done; cards "$(card 5 Queued 3 "$W")"; exr
chk "EX5 pass rows: no exam" '[[ $LOG != *"exam claude"* ]] && [ "$(hbexam)" = "" ]'
reset; ex; exrow "$(now_stamp '1 hour ago')" claude5 no; exrow s claude6 yes; cards "$(card 5 Queued 3 "$W")"; exr
chk "EX6 fail row 1 h old: no retry" '[[ $LOG != *"exam claude"* ]]'
chk "EX7 fail row: one alert, claude5 exam-failed (#924)" '[ "$(grep -c "alert Worker claude5 failed the exam" "$T/sec.log")" = 1 ] && [ "$(hbst claude5)" = exam-failed ]'
exr
chk "EX8 alert is not repeated next tick" '[ "$(grep -c "failed the exam" "$T/sec.log")" = 1 ]'
reset; ex; exrow "$(now_stamp '7 hours ago')" claude5 no; exrow s claude6 yes; cards "$(card 5 Queued 3 "$W")"; exr
chk "EX9 fail row 7 h old: exam retried" '[[ $LOG == *"exam claude5"* ]]'
reset; ex; exrow s claude6 yes; cards "$(card 5 Queued 3 "$W")"; exr --dry-run
chk "EX10 dry run shows the exam, starts nothing" '[[ $OUT == *"claude5: no exam pass; exam 231-aborted-run would start"* ]] && [[ $LOG != *"exam claude"* ]]'
# #924: a failed exam blocks every card; the alert names the reason
reset; ex; exrow "$(now_stamp '1 hour ago')" claude5 no; cards "$(card 5 Queued 3 "$W")"
mkdir -p "$STATE_DIR/exam-auto"; echo claude5 >"$STATE_DIR/exam-auto/who"
echo "Not logged in - Please run /login" >"$STATE_DIR/exam-auto/last.log"; rm -f "$T/sec.log"
ROUTE_WORKERS=claude5 exr
chk "EX11 last exam failed: no start, state exam-failed" '[[ $LOG != *"start claude5"* && $OUT == *"claude5: last exam failed"* ]] && [ "$(hbst claude5)" = exam-failed ]'
chk "EX12 alert names the reason (Not logged in)" 'grep -q "failed the exam: Not logged in" "$T/sec.log"'
reset; ex; exrow "$(now_stamp '1 hour ago')" claude5 no; exrow "$(now_stamp '10 minutes ago')" claude5 yes; cards "$(card 5 Queued 3 "$W")"
ROUTE_WORKERS=claude5 exr
chk "EX13 a later pass row: the card starts" '[[ $LOG == *"start claude5 5"* ]]'
rm -f "$T/sec.log"; ROUTE_EXAM_AUTO=off; export ROUTE_WORKERS=claude2

# #924: a run that ends "Not logged in" marks the worker, card not blamed
LM=$STATE_DIR/LOGIN-MISSING/claude2
lg() { reset; rm -rf "$STATE_DIR/LOGIN-MISSING"; cards "$(card 5 Queued 3 "$W")"; r
  cards "$(card 5 Now 3 "$W")"; printf '{"result":"%s"}' "$1" >"$T/out/5.out"
  rm -rf "$T/proc/45"; : >"$T/log"; rm -f "$T/sec.log"; r; }
lg "Not logged in $(printf '\xc2\xb7') Please run /login"
chk "LG1 marked login-missing, card to Queued, no failure" '[ -e "$LM" ] && [[ $OUT == *"Not logged in -> worker marked"* && $LOG == *"move 5 Queued"* && $LOG == *"is not logged in; card back to Queued"* && $LOG != *"failure 1"* ]] && [ "$(nfail)" = 0 ]'
chk "LG2 one alert names the worker" '[ "$(grep -c "alert Worker claude2 is not logged in" "$T/sec.log")" = 1 ]'
cards "$(card 5 Queued 3 "$W")"; : >"$T/log"; r
chk "LG3 next tick: no start, state login-missing" '[[ $LOG != *start* ]] && [ "$(hbst claude2)" = login-missing ]'
touch -d "1 hour ago" "$LM"; exrow "$(now_stamp '10 minutes ago')" claude2 yes; : >"$T/log"; r
chk "LG4 pass row newer than the mark: cleared, card starts" '[ ! -e "$LM" ] && [[ $LOG == *"start claude2 5"* ]]'
lg "Done. Fixed the Not logged in message"
chk "LG5 the words mid-message: normal failure, no mark" '[ ! -e "$LM" ] && [[ $LOG == *"failure 1"* ]]'
lg "Not logged in"; ex; cards "$(card 5 Queued 3 "$W")"; ROUTE_WORKERS=claude2 exr
chk "LG6 exam auto on: the marked worker sits the exam despite its old pass" '[[ $LOG == *"exam claude2 231-aborted-run"* && $LOG != *"start claude2"* ]]'
sleep 0.5; rm -rf "$STATE_DIR/exam-auto"
lg "Not logged in"; ex; cards "$(card 5 Queued 3 "$W")"; mkdir -p "$STATE_DIR/STOP-ONE"; : >"$STATE_DIR/STOP-ONE/claude2"; : >"$T/log"; ROUTE_WORKERS=claude2 exr
chk "LG7 STOP-ONE + login mark: stopped wins, no exam, no start" '[ -e "$LM" ] && [[ $LOG != *"exam claude2"* && $LOG != *"start claude2"* ]] && [ "$(hbst claude2)" = stopped ]'
rm -rf "$STATE_DIR/STOP-ONE"
sleep 0.5; rm -rf "$STATE_DIR/LOGIN-MISSING" "$STATE_DIR/exam-auto"; ROUTE_EXAM_AUTO=off; export ROUTE_WORKERS=claude2

# #877: hold a Queued card whose plan files overlap a card in Now
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"
printf 'tools/route-start\nwiki/a.md\n' >"$T/files-5"; printf 'tools/route-start\n' >"$T/files-6"; r
chk "O1 overlap with a Now card: held, logged, no start" '[[ $OUT == *"#5 held: file overlap with #6"* ]] && [[ $LOG != *"start claude2 5"* ]]'
printf 'tools/other\n' >"$T/files-5"; rm -f "$T/routes.db"; : >"$T/log"; r
chk "O2 different files: starts" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"; printf 'tools/x\n' >"$T/files-6"; r
chk "O3 no paths in the candidate plan: no hold (never starve)" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"; printf 'tools/x\n' >"$T/files-5"; r
chk "O4 no paths in the Now plan: no hold" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"; echo tools/x >"$T/files-5"; echo tools/x >"$T/files-6"; echo fail >"$T/files-6"; r
chk "O5 lookup fails: no hold" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")"; echo tools/x >"$T/files-5"; r
chk "O6 no Now card: no lookup, no hold" '[[ $LOG == *"start claude2 5"* ]] && [[ $LOG != *"files --files"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Queued 1 "$W")" "$(card 7 Now 1 "$W")"; echo tools/x >"$T/files-5"; echo tools/x >"$T/files-6"; echo tools/y >"$T/files-7"
ROUTE_WORKERS="claude2 claude3" r
chk "O7 two overlapping Queued cards, two idle workers: only one starts" '[ "$(grep -c "^start" "$T/log")" = 1 ]'

# #939: the heartbeat verdict of a no-cards worker says why (causes A-H)
whyj() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))["workers"][sys.argv[2]]
print(d["state"], json.dumps(d.get("why"), sort_keys=True))' "$HB" "${1:-claude2}"; }
sub() { printf '{"number":%s,"status":"Queued","prio":1,"pin":false,"state":"OPEN","title":"x (part of #%s)","labels":[%s]}' "$1" "$2" "$W"; }
reset; cards "$(card 5 Now 1 "$W")"; r
chk "NC1 A: nothing queued" '[ "$(whyj)" = "no-cards {\"A\": [0, []]}" ]'
reset; cards "$(card 5 Queued 1 "$MGR")" "$(card 6 Queued 1 "$MGR")" "$(card 7 Queued 1 "$MGR")" "$(card 8 Queued 1 "$MGR")"; r
chk "NC2 B: manager label, count 4, first 3 numbers" '[ "$(whyj)" = "no-cards {\"B\": [4, [5, 6, 7]]}" ]'
reset; cards "$(card 5 Queued 1 "$BL")"; r
chk "NC3 C: blocked" '[ "$(whyj)" = "no-cards {\"C\": [1, [5]]}" ]'
reset; cards "$(card 5 Queued 1 "$W")" "$(printf '{"number":6,"status":"Now","prio":1,"pin":false,"state":"OPEN","title":"x (part of #5)","labels":[%s]}' "$W")"; r
chk "NC4 D: parent of an open sub-card; idle line says so" '[ "$(whyj)" = "no-cards {\"D\": [1, [5]]}" ] && [[ $OUT == *"(Queued: #5 parent of open sub-cards)"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"; ROUTE_WORKERS=claude5 r
chk "NC5 E: hint, no exam" '[ "$(whyj claude5)" = "no-cards {\"E\": [1, [5]]}" ]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"; echo tools/x >"$T/files-5"; echo tools/x >"$T/files-6"; r
chk "NC6 F: file overlap" '[ "$(whyj)" = "no-cards {\"F\": [1, [5]]}" ]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 9 Now 0 "$W,\"P0\"")"; p0 9; r
chk "NC7 G: P0 on, normal card waits (p0-standby)" '[ "$(whyj)" = "p0-standby {\"G\": [1, [5]]}" ]'
reset; cards "$(card 31 Queued 1 "$W")"; echo '[{"state":"OPEN","url":"u/pull/9","fix":""}]' >"$T/prs/31"; r
chk "NC8 H: card freed (adopted PR)" '[ "$(whyj)" = "no-cards {\"H\": [1, [31]]}" ]'
reset; cards "$(card 5 Queued 1 "$W")"; r
chk "NC9 a started worker has no why key" '[ "$(whyj)" = "busy null" ]'

# BR: #993 a browser-check card needs CHECK_MIN_MB + 400 MB on a local host
reset; rm -f "$T"/browser-*; touch "$T/browser-5"; cards "$(card 5 Queued 1 "$W")"; r
chk "BR1 local 1953 MB: browser card assigned, no lookup" '[[ $LOG == *"start claude2 5"* ]] && [[ $LOG != *"browser 5"* ]]'
reset; touch "$T/browser-5"; cards "$(card 5 Queued 1 "$W")" "$(card 6 Queued 2 "$W")"
printf 'MemTotal: 978000 kB\nMemAvailable: 900000 kB\n' >"$T/meminfo"; r
chk "BR2 local 955 MB: browser card held, the other one starts" '[[ $OUT == *"#5 held for claude2: host too small for the browser check (955 MB < 1200)"* ]] && [[ $LOG == *"start claude2 6"* ]] && [[ $LOG != *"start claude2 5"* ]]'
host 1000000 0.50; rm -f "$T"/browser-*


# #1210: DEPLOY_WORKER gets `deploy` cards, first; others never do
D='"deploy"'
reset; cards "$(card 5 Queued 1 "$D")" "$(card 6 Queued 2 "$W")"
DEPLOY_WORKER=claude3 r
chk "DW1 deploy card skips claude2, it takes #6" '[[ $LOG == *"start claude2 6"* && $LOG != *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Queued 2 "$D")"
DEPLOY_WORKER=claude2 ROUTE_WORKERS="claude2 claude3" r
chk "DW2 deploy worker takes #6 first" '[[ $LOG == *"start claude2 6"* && $LOG == *"start claude3 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")"
DEPLOY_WORKER=claude2 r
chk "DW3 no deploy card: normal card" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$D")"; r
chk "DW4 unset: old behaviour" '[[ $LOG == *"start claude2 5"* ]]'

# #4962: each tick with a P0 set runs the heal command; no P0: not
HC=$T/heal.calls; printf '#!/bin/sh\necho "$@" >>%s\n' "$HC" >"$T/heal-stub"; chmod +x "$T/heal-stub"
reset; : >"$HC"; cards "$(card 5 Queued 1 "$W")" "$(card 9 Now 0 "$W")"; p0 9
ROUTE_HEAL_CMD="$T/heal-stub" r
chk "HL1 P0 set: router calls heal-p0-labels" '[[ $(cat "$HC") == "heal-p0-labels" ]]'
reset; : >"$HC"; cards "$(card 5 Queued 1 "$W")"
ROUTE_HEAL_CMD="$T/heal-stub" r
chk "HL2 no P0: heal not called" '[[ ! -s "$HC" ]]'
