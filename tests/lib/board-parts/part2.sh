# shellcheck shell=bash
# Part 2 of test_board.sh, sourced by it (#1048): the whole file made
# the linter use 300+ MB. Same shell and variables; it sees
# each part alone, so SC2154 (unassigned variable) is off.
# shellcheck disable=SC2016,SC2034,SC2154
# #752: back to Queued clears the Agent; Verify keeps it
printf '91 claude2\n' > "$T/now.txt"; $B sync-now >/dev/null
check "34r setup: #91 Now with Agent claude2" '[ "$(agent 91)" = claude2 ]'
: > "$T/now.txt"; $B sync-now >/dev/null
check "34r sync-now: card back to Queued loses its Agent (#752)" '$B list Queued | grep -q "^#91 " && [ "$(agent 91)" = - ]'
printf '90 claude\n' > "$T/now.txt"; $B sync-now >/dev/null; $B verify 90 --no-test t >/dev/null
$B focus 90 >/dev/null; : > "$T/now.txt"; $B sync-now >/dev/null
check "34s sync-now: card back to Verify keeps its Agent (#752)" '$B list Verify | grep -q "^#90 " && [ "$(agent 90)" != - ]'
# #968: grace period: a Now card leaves only after its line has been
# gone NOW_GRACE_MIN minutes; a line back in time moves nothing
edits() { python3 -c 'import json,sys; print(sum(1 for c in json.load(open(sys.argv[1]))["calls"] if c[:2]==["project","item-edit"] and "F1" in c))' "$STATE"; }
printf '91 claude2\n' > "$T/now.txt"; $B sync-now >/dev/null
e0=$(edits); : > "$T/now.txt"
out=$(NOW_GRACE_MIN=30 BOARD_TIME=1000000 $B sync-now 2>&1)
check "34ga grace: line gone, card stays in Now, no move (#968)" '[ "$out" = "Now: (empty)" ] && $B list Now | grep -q "^#91 " && [ "$(edits)" = "$e0" ] && grep -q "\"91\": 1000000" "$BOARD_GONE"'
out=$(NOW_GRACE_MIN=30 BOARD_TIME=1001000 $B focus 90 2>&1)
check "34gb grace: focus elsewhere inside grace keeps #91 Now (#968)" '[[ "$out" != *"#91 ->"* ]] && $B list Now | grep -q "^#91 "'
out=$(NOW_GRACE_MIN=30 BOARD_TIME=1001100 $B move 90 Verify 2>&1)
check "34gb2 grace: an explicit move out of Now stays immediate (#968)" '$B list Verify | grep -q "^#90 "'
printf '91 claude2\n' > "$T/now.txt"
out=$(NOW_GRACE_MIN=30 BOARD_TIME=1001200 $B sync-now 2>&1)
check "34gc grace: line back after 20 min, #91 never left Now, gone memory cleared (#968)" '[[ "$out" != *"#91 ->"* ]] && $B list Now | grep -q "^#91 " && [ "$(cat "$BOARD_GONE")" = "{}" ]'
: > "$T/now.txt"; NOW_GRACE_MIN=30 BOARD_TIME=2000000 $B sync-now >/dev/null
check "34gf grace: held card tagged {grace} in the snapshot (#1662)" 'grep -q "^#91 \[Now\].* {grace}" "$T/snap"'
e0=$(edits); out=$(NOW_GRACE_MIN=30 BOARD_TIME=2001860 $B sync-now 2>&1)
check "34gd grace: line gone 31 min, exactly one move -> Queued (#968)" '[[ "$out" == *"#91 -> Queued (not active)"* ]] && [ $(( $(edits) - e0 )) = 1 ] && [ -z "$($B list Now | grep "^#")" ]'
NOW_GRACE_MIN=30 BOARD_TIME=2001900 $B sync-now >/dev/null
check "34gg grace: past grace the snapshot drops {grace} (#1662)" '! grep -q "{grace}" "$T/snap"'
check "34ge grace: next run forgets the moved card (#968)" '[ "$(cat "$BOARD_GONE")" = "{}" ]'
# #380: a stale task line must not pull a card out of Verify
printf '90 claude\n' > "$T/now.txt"; $B sync-now >/dev/null; $B verify 90 >/dev/null
out=$($B sync-now 2>&1)
check "34m sync-now: card in Verify stays in Verify (#380)" '[[ "$out" != *"#90 -> Now"* ]] && [[ "$($B list Verify)" == *"#90 "* ]] && [ -z "$($B list Now | grep "^#")" ]'
$B move 90 Queued >/dev/null; : > "$T/now.txt"; $B sync-now >/dev/null
# #657: a task line must not pull a card out of Pending approval / Waiting on user
for col in "Pending approval" "Waiting on user"; do
  $B move 90 "$col" >/dev/null; printf '90 claude\n' > "$T/now.txt"
  out=$($B sync-now 2>&1)
  check "34n sync-now: card in $col stays there (#657)" '[[ "$out" != *"#90 -> Now"* ]] && $B list "$col" | grep -q "^#90 " && [ -z "$($B list Now | grep "^#")" ]'
done
$B move 90 Queued >/dev/null; : > "$T/now.txt"; $B sync-now >/dev/null
out=$(BOARD_NOW=false $B sync-now 2>&1); rc=$?
check "34k sync-now, rule fails: error, board unchanged" '[ $rc -ne 0 ] && [[ "$out" == *"board unchanged"* ]]'
# #553: the active P0 card stays Now with no task line
printf '91 claude2\n' > "$T/now.txt"; $B sync-now >/dev/null
echo '{"card": 90}' > "$STATE_DIR/P0"
out=$($B sync-now 2>&1)
check "34n P0 set, no line for it: card in Now with the line's card (#553)" '[[ "$out" == *"#90 -> Now (focus)"* && "$out" == *"Now: #91 #90"* ]]'
out=$($B sync-now 2>&1)
check "34o P0 sync again: idempotent (#553)" '[ "$out" = "Now: #91 #90" ]'
$B verify 90 --no-test t >/dev/null; out=$($B sync-now 2>&1)
check "34p P0 card in Verify comes back to Now, QA row gone, no way back (#2674)" '[[ "$out" == *"#90 -> Now (focus)"* && "$out" == *"Now: #91 #90"* ]] && ! grep -q "^90	" "$BOARD_QA" && ! grep -q "\"90\"" "$BOARD_PRIOR"'
rm "$STATE_DIR/P0"; out=$($B sync-now 2>&1)
check "34p2 it then leaves Now for Queued, not Verify (#2674)" '$B list Queued | grep -q "^#90 "'
echo '{"card": 92}' > "$STATE_DIR/P0"; $B verify 90 --no-test t >/dev/null; out=$($B sync-now 2>&1)
check "34p3 a non-P0 card in Verify stays (#2674)" '[ "$out" = "Now: #91 #92" -o "$out" = "Now: #91" ] && $B list Verify | grep -q "^#90 "'
echo '{"card": 90}' > "$STATE_DIR/P0"
$B move 90 Queued >/dev/null
echo '{"card": "x"}' > "$STATE_DIR/P0"; out=$($B sync-now 2>&1)
check "34q P0 bad card: warning, today's behaviour (#553)" '[[ "$out" == *"WARNING"* && "$out" == *"Now: #91"* && "$out" != *"#90"* ]]'
echo 'not json' > "$STATE_DIR/P0"; out=$($B sync-now 2>&1)
check "34r P0 not JSON: warning, today's behaviour (#553)" '[[ "$out" == *"WARNING"* && "$out" == *"Now: #91"* ]]'
# #573: a P0 card in Waiting on user is left alone
echo '{"card": 90}' > "$STATE_DIR/P0"
icomment 90 "[claude] Which? <!-- ask: a|b -->"
$B move 90 "waiting on user" >/dev/null; out=$($B sync-now 2>&1)
check "34t P0 card in Waiting on user stays there (#573)" '[ "$out" = "Now: #91" ] && $B list "Waiting on user" | grep -q "^#90 "'
$B move 90 Queued >/dev/null; out=$($B sync-now 2>&1)
check "34u P0 card in Queued still goes to Now (#573)" '[[ "$out" == *"#90 -> Now (focus)"* ]]'
# #589: the active P0 card is tagged {p0-active} (list + snapshot)
out=$($B list Now 2>&1)
check "34v list: P0 card tagged, others not (#589)" '[[ "$out" == *"#90 [Now] "*"{p0-active}"* ]] && ! printf "%s\n" "$out" | grep -v "^#90 " | grep -q p0-active'
check "34w snapshot line of the P0 card tagged once (#589)" '[ "$(grep "^#90 " "$T/snap" | grep -o "{p0-active}" | wc -l)" = 1 ] && ! grep -v "^#90 " "$T/snap" | grep -q p0-active'
echo 'not json' > "$STATE_DIR/P0"; out=$($B list Now 2>&1)
check "34x bad P0 file: list has no WARNING, no tag (#589)" '[[ "$out" != *WARNING* && "$out" != *p0-active* ]]'
echo '{"card": 90}' > "$STATE_DIR/P0"
$B move 90 Queued >/dev/null
rm "$STATE_DIR/P0"; out=$($B sync-now 2>&1)
check "34s no P0 file: today's behaviour, no warning (#553)" '[ "$out" = "Now: #91" ]'
$B move 90 Queued >/dev/null
check "34y P0 cleared: next move drops the stale tag (#589)" 'grep -q "^#90 " "$T/snap" && ! grep -q p0-active "$T/snap" && ! $B list Queued | grep -q p0-active'
unset BOARD_NOW
# #219: real rule; extra status dir from board.env, not the env
mkdir -p "$T/sd1" "$T/sd2"; cp "$T/board.env" "$T/board.env.bak"
echo "CLAUDE_STATUS_DIRS=$T/sd2" >> "$T/board.env"
printf '{"name":"claude2","time":%s,"text":"x"}' "$(date +%s)" > "$T/sd2/c2.json"
printf '{"time":1,"task":"#90 work"}' > "$T/sd2/c2.task"
# shellcheck disable=SC2086  # $B is "python3 -I PATH" on purpose
out=$(env -u CLAUDE_STATUS_DIRS STATE_DIR="$T/sd1" $B sync-now 2>&1); rc=$?
check "34l sync-now reads CLAUDE_STATUS_DIRS from board.env (#219)" '[ $rc -eq 0 ] && [[ "$out" == *"Now: #90"* ]] && [ "$(agent 90)" = claude2 ]'
# #395: two Claudes, multi-number lines -> exactly 2 Now cards
printf '{"time":1,"task":"#90 #2 #91 work"}' > "$T/sd2/c2.task"
printf '{"name":"claude","time":%s,"text":"x"}' "$(date +%s)" > "$T/sd2/c1.json"
printf '{"time":1,"task":"#91 #90 x"}' > "$T/sd2/c1.task"
# shellcheck disable=SC2086  # $B is "python3 -I PATH" on purpose
out=$(env -u CLAUDE_STATUS_DIRS STATE_DIR="$T/sd1" $B sync-now 2>&1)
check "34m sync-now: first #N per task line only, 2 Claudes -> 2 Now (#395)" '[[ "$out" == *"Now: #91 #90"* ]] && [ "$($B list Now | grep -c "^#")" = 2 ]'
cp "$T/board.env.bak" "$T/board.env"; rm -r "$T/sd1" "$T/sd2"
# #107: focus sets the Agent field; board agent N NAME by hand
$B move 91 Queued >/dev/null; out=$($B focus 91 2>&1); rc=$?
check "AG1 focus sets Agent to this agent (#107)" '[ $rc -eq 0 ] && [ "$(agent 91)" = claude ] && [[ "$out" != *warning* ]]'
out=$($B agent 91 Claude2 2>&1); rc=$?
check "AG2 agent N NAME sets it by hand, any case (#107)" '[ $rc -eq 0 ] && [ "$out" = "#91: agent Claude2" ] && [ "$(agent 91)" = claude2 ]'
out=$($B agent 91 nobody 2>&1); rc=$?
check "AG3 unknown agent: warning, rc 1, unchanged (#107)" '[ $rc -eq 1 ] && [[ "$out" == *"no option '"'"'nobody'"'"'"* ]] && [ "$(agent 91)" = claude2 ]'
out=$($B agent 91 - 2>&1); rc=$?
check "AG6 agent N - clears it (#357)" '[ $rc -eq 0 ] && [ "$out" = "#91: agent cleared" ] && [ "$(agent 91)" = - ]'
out=$(FAKE_NO_AGENT=1 $B agent 91 - 2>&1); rc=$?
check "AG7 clear, no Agent field: warning, rc 1 (#357)" '[ $rc -eq 1 ] && [[ "$out" == *"no Agent field"* ]]'
# #665: ensure-agent adds an option without losing ids or card values
$B agent 91 claude2 >/dev/null
mut() { python3 -c 'import json,sys; print(sum(1 for c in json.load(open(sys.argv[1]))["calls"] if "updateProjectV2Field" in " ".join(c)))' "$STATE"; }
opts() { python3 -c 'import json,sys; print(" ".join(o["name"]+":"+o["id"] for o in json.load(open(sys.argv[1]))["agent_opts"]))' "$STATE"; }
out=$($B ensure-agent claude5 2>&1); rc=$?
check "EA1 ensure-agent adds the option, keeps ids a1 a2 and the card value (#665)" '[ $rc -eq 0 ] && [[ "$out" == *"added; 2 existing ids kept"* ]] && [[ "$(opts)" == "claude:a1 claude2:a2 claude5:n1" ]] && [ "$(agent 91)" = claude2 ]'
check "EA2 the old options keep color and description (#665)" 'python3 -c "import json,sys; o=json.load(open(sys.argv[1]))[\"agent_opts\"]; sys.exit(not (o[0][\"color\"]==\"GRAY\" and o[0][\"description\"]==\"first\" and o[1][\"color\"]==\"BLUE\"))" "$STATE"'
out=$($B agent 91 claude5 2>&1); rc=$?
check "EA3 the new option can be set on a card (#665)" '[ $rc -eq 0 ] && [ "$(agent 91)" = claude5 ]'
n=$(mut); out=$($B ensure-agent claude5 2>&1); rc=$?
check "EA4 second run: exists, no second mutation (#665)" '[ $rc -eq 0 ] && [[ "$out" == *exists* ]] && [ "$(mut)" = "$n" ]'
out=$($B ensure-agent Claude5 2>&1); rc=$?
check "EA5 name check is case-insensitive: no change (#665)" '[ "$(mut)" = "$n" ]'
out=$($B ensure-agent 'x"y' 2>&1); rc=$?
check "EA6 bad name refused, no mutation (#665)" '[ $rc -ne 0 ] && [[ "$out" == *"bad agent name"* ]] && [ "$(mut)" = "$n" ]'
out=$(FAKE_NO_AGENT=1 $B ensure-agent claude6 2>&1); rc=$?
check "EA7 no Agent field: error, no mutation (#665)" '[ $rc -ne 0 ] && [[ "$out" == *"no Agent field"* ]] && [ "$(mut)" = "$n" ]'
out=$(FAKE_DROP_IDS=1 $B ensure-agent claude6 2>&1); rc=$?
check "EA8 ids changed by GitHub: loud error (#665)" '[ $rc -ne 0 ] && [[ "$out" == *"option ids changed"* ]]'
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s.pop("agent_opts"); json.dump(s,open(sys.argv[1],"w"))' "$STATE"
$B agent 91 claude2 >/dev/null
$B agent 91 claude2 >/dev/null
$B move 91 Queued >/dev/null; out=$(FAKE_NO_AGENT=1 $B focus 91 2>&1); rc=$?
check "AG4 no Agent field: warning, focus still moves (#107)" '[ $rc -eq 0 ] && [[ "$out" == *"#91 -> Now (focus)"* && "$out" == *"warning: project has no Agent field"* && "$out" != *"Agent not set"* ]] && $B list Now | grep -q "^#91 "'
$B move 91 Queued >/dev/null; out=$(CLAUDE_AGENT=claude2 $B focus 91 2>&1)
check "AG5 CLAUDE_AGENT picks the agent (#107)" '[ "$(agent 91)" = claude2 ]'
$B move 91 Queued >/dev/null; $B move 90 Queued >/dev/null
# #83: QA watch. verify -> Verify + due row; qa-due lists due rows only.
out=$(QA_HOURS=0 $B verify 90 "search bar" --no-test t 2>&1); rc=$?
check "35 verify: card -> Verify, due row written (#83)" '[ $rc -eq 0 ] && [[ "$out" == "#90 -> Verify (QA due "* ]] && $B list Verify | grep -q "^#90 " && grep -q "^90	.*	search bar$" "$BOARD_QA"'
out=$($B verify 91 --no-test t 2>&1)
check "36 verify again later: one row per card, default 48 h (#167)" '[ $(grep -c "" "$BOARD_QA") = 2 ] && [ $(( $(awk -F"\t" "\$1==91{print \$2}" "$BOARD_QA") - $(date +%s) )) -gt 172000 ]'
# #593: lint flags an open Verify card with no QA watch row
out=$($B lint 2>&1)
check "36b lint: watched Verify cards not flagged (#593)" '[[ "$out" != *"in [Verify] with no QA watch"* ]]'
cp "$BOARD_QA" "$T/qa.keep"; grep -v "^91	" "$T/qa.keep" > "$BOARD_QA"
out=$($B lint 2>&1)
check "36c lint: unwatched Verify card flagged, watched one not (#593)" '[[ "$out" == *"#91 in [Verify] with no QA watch"* && "$out" != *"#90 in [Verify]"* ]]'
cp "$T/qa.keep" "$BOARD_QA"
$B move 91 Queued >/dev/null; $B move 91 Verify >/dev/null
check "36d plain move to Verify writes a default watch row (#593)" '[ "$(grep -c "^91	" "$BOARD_QA")" = 1 ] && [ $(( $(awk -F"\t" "\$1==91{print \$2}" "$BOARD_QA") - $(date +%s) )) -gt 172000 ]'
n=$(grep -c "" "$T/state.json"); calls_before=$(python3 -c "import json,sys; print(len(json.load(open(sys.argv[1]))[\"calls\"]))" "$STATE")
out=$($B qa-due 2>&1); rc=$?
check "37 qa-due: only due cards, no gh calls" '[ $rc -eq 0 ] && [[ "$out" == "#90 QA due"*"search bar" ]] && [[ "$out" != *"#91"* ]] && [ "$(python3 -c "import json,sys; print(len(json.load(open(sys.argv[1]))[\"calls\"]))" "$STATE")" = "$calls_before" ]'
QA_HOURS=0 $B verify 90 "again" --no-test t >/dev/null
check "38 verify same card twice: row replaced" '[ $(grep -c "^90	" "$BOARD_QA") = 1 ] && grep -q "^90	.*	again$" "$BOARD_QA"'
# #439: say(ok|problem) calls `board verify --no-test`; that call must not
# call say again (no loop). Real board, logging secretary stub.
printf '#!/bin/bash\necho "$*" >> "%s"\n' "$T/sec439.log" > "$T/sec439"; chmod +x "$T/sec439"
: > "$T/sec439.log"
SECRETARY=$T/sec439 $B verify 90 "x" --no-test "ok|problem steps posted by say" >/dev/null 2>&1; rc=$?
check "38b verify --no-test never calls secretary say (no loop, #439)" '[ $rc -eq 0 ] && [ ! -s "$T/sec439.log" ]'
$B move 90 Done --user-asked >/dev/null
check "39 move off Verify: row removed" '! grep -q "^90	" "$BOARD_QA" && grep -q "^91	" "$BOARD_QA"'
out=$(BOARD_QA=$T/missing/qa.tsv $B qa-due 2>&1); rc=$?
check "39b qa-due with no file: silent, ok" '[ $rc -eq 0 ] && [ -z "$out" ]'
# #83: status notes during the watch (every QA_NOTE_HOURS, default 24 since #167).
now=$(date +%s)
printf '70\t%s\tmid card\n71\t%s\tnew card\n' $((now + 23*3600)) $((now + 47*3600)) >> "$BOARD_QA"
out=$($B qa-due 2>&1); rc=$?
check "39c qa-due: note due at 24 h in, not before" '[ $rc -eq 0 ] && [[ "$out" == *"#70 QA note due (25 h in): mid card"* ]] && [[ "$out" != *"#71"* ]]'
out=$($B qa-noted 70 2>&1); rc=$?
check "39d qa-noted: note time saved, no longer due" '[ $rc -eq 0 ] && [[ "$($B qa-due)" != *"#70"* ]] && grep -q "^70	" "$BOARD_QA.notes"'
out=$(QA_NOTE_HOURS=0.5 $B qa-due 2>&1)
check "39e QA_NOTE_HOURS: later note due again after the interval" '[[ "$out" != *"#70"* ]] && [[ "$out" == *"#71 QA note due (1 h in)"* ]]'
out=$($B qa-noted 999 2>&1); rc=$?
check "39f qa-noted on a card not in watch: error" '[ $rc -ne 0 ] && [[ "$out" == *"not in QA watch"* ]]'
$B qa-noted 91 >/dev/null; $B move 91 Done --user-asked >/dev/null
check "39g move off Verify: note row removed too" '! grep -q "^91	" "$BOARD_QA.notes" && grep -q "^70	" "$BOARD_QA.notes"'
# #167: qa-close closes due watches still in Verify; others just drop.
$B move 90 Queued >/dev/null; $B move 91 Queued >/dev/null
QA_HOURS=0 $B verify 90 x --no-test t >/dev/null
printf '91\t%s\tanswered\n' $(( $(date +%s) - 60 )) >> "$BOARD_QA"
icomment 90 "[claude] shipped, please check"
QA_HOURS=0 $B verify 2 y --no-test t >/dev/null; icomment 2 "[claude] done"; icomment 2 "looks wrong"
out=$($B qa-close 2>&1); rc=$?
cn() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("closenotes",{}).get(sys.argv[2],""))' "$STATE" "$1"; }
check "QC6 user replied but card still in Verify: -> Queued, not closed" '[[ "$out" == *"#2 -> Queued (user replied; not closed)"* ]] && [ "$(state 2)" = OPEN ] && [ -z "$(cn 2)" ] && $B list Queued | grep -q "^#2 "'
out=$(echo "$out" | grep -v "^#2 ")
check "QC1 due in Verify: closed with [claude] note (secretary skips it), -> Done" '[ $rc -eq 0 ] && [ "$out" = "#90 -> Done (closed due to no response after 48 hours)" ] && [ "$(state 90)" = CLOSED ] && [ "$(cn 90)" = "[claude] closed due to no response after 48 hours" ] && $B list Done | grep -q "^#90 "'
check "QC2 due but moved on (user replied): row dropped, stays open" '[ "$(state 91)" = OPEN ] && [ -z "$(cn 91)" ] && ! grep -q "^9[01]	" "$BOARD_QA"'
check "QC3 not yet due: row kept" 'grep -q "^70	" "$BOARD_QA" && grep -q "^71	" "$BOARD_QA"'
out=$($B move 90 Done 2>&1); rc=$?
check "QC4 move closed issue to Done: allowed (lint sync)" '[ $rc -eq 0 ] && [ "$out" = "#90 -> Done" ]'
out=$($B move 90 Done --force 2>&1); rc=$?
check "QC5 move: unknown flag is a usage error" '[ $rc -eq 2 ]'
# #2990: qa-close cap, oldest due first, rolling hour, failing gh keeps the row.
rm -f "$BOARD_QA.closes"; : > "$BOARD_QA"
cap_ids=""
for k in $(seq 1 5); do
  c=$($B add Queued "cap card $k" | grep -o '#[0-9]*' | head -1 | tr -d '#'); cap_ids="$cap_ids $c"
  $B move $c Verify --user-asked >/dev/null 2>&1 || $B move $c Verify >/dev/null
  printf '%s\t%s\tcap\n' $c $(( $(date +%s) - 1000 + k*10 )) >> "$BOARD_QA"
done
set -- $cap_ids; first=$1; third=$3; fourth=$4; last=$5
out=$(FAKE_CLOSE_FAIL=1 QA_CLOSE_PER_HOUR=3 $B qa-close 2>&1); rc=$?
check "QC7 failing gh close: run stops, that row stays" '[ $rc -ne 0 ] && grep -q "^$first	" "$BOARD_QA" && [ "$(state $first)" = OPEN ] && [ ! -s "$BOARD_QA.closes" ]'
out=$(QA_CLOSE_PER_HOUR=3 $B qa-close 2>&1); rc=$?
check "QC8 cap 3 of 5 due: oldest 3 closed, 2 stay due, message" '[ $rc -eq 0 ] && [ "$(state $first)" = CLOSED ] && [ "$(state $third)" = CLOSED ] && [ "$(state $fourth)" = OPEN ] && grep -q "^$last	" "$BOARD_QA" && [[ "$out" == *"qa-close: 2 left for later (cap)"* ]]'
qc9n=$(calls | wc -l)
out=$(QA_CLOSE_PER_HOUR=3 $B qa-close 2>&1)
check "QC9 same hour again: nothing more closed" '[ "$(state $fourth)" = OPEN ] && [[ "$out" == *"qa-close: 2 left for later (cap)"* ]]'
check "QC9b cap used up: no project listing call (#3376)" '[ "$(calls | sed -n "$((qc9n+1)),\$p" | grep -c "items(first")" -eq 0 ]'
python3 - "$BOARD_QA.closes" <<'PY'
import sys,time
open(sys.argv[1],"w").write("".join("%d\n" % (time.time()-3700) for _ in range(3)))
PY
out=$(QA_CLOSE_PER_HOUR=3 $B qa-close 2>&1)
check "QC10 an hour later: the rest close, no cap line" '[ "$(state $fourth)" = CLOSED ] && [ "$(state $last)" = CLOSED ] && [[ "$out" != *"left for later"* ]] && ! grep -q "^$last	" "$BOARD_QA"'
# #3394: no QA_CLOSE_PER_HOUR set -> default cap 120 (closes >60 in one run).
cp "$STATE" "$T/qc11.state"; cp "$BOARD_QA" "$T/qc11.qa"; cp "$BOARD_QA.closes" "$T/qc11.cl"
rm -f "$BOARD_QA.closes"; : > "$BOARD_QA"; ids=""
for k in $(seq 1 62); do
  c=$($B add Queued "cap120 card $k" | grep -o '#[0-9]*' | head -1 | tr -d '#'); ids="$ids $c"
  $B move $c Verify --user-asked >/dev/null 2>&1 || $B move $c Verify >/dev/null
  printf '%s\t%s\tcap\n' $c $(( $(date +%s) - 1000 + k )) >> "$BOARD_QA"
done
set -- $ids; c1=$1; c60=${60}; c61=${61}; c62=${62}
out=$(env -u QA_CLOSE_PER_HOUR $B qa-close 2>&1); rc=$?
check "QC11 default cap 120: all 62 due closed (>60), no cap line" '[ $rc -eq 0 ] && [ "$(grep -c "> Done" <<<"$out")" -eq 62 ] && [ "$(state $c1)" = CLOSED ] && [ "$(state $c60)" = CLOSED ] && [ "$(state $c62)" = CLOSED ] && [[ "$out" != *"left for later"* ]]'
# #3394: write budget. 391 writes in the last hour (+ 50 an hour old, not counted), budget 400:
# a close is 3 writes, so 3 closes fit (391 -> 400) and the other 2 stay due.
rm -f "$BOARD_QA.closes"; : > "$BOARD_QA"; ids=""
for k in $(seq 1 5); do
  c=$($B add Queued "budget card $k" | grep -o '#[0-9]*' | head -1 | tr -d '#'); ids="$ids $c"
  $B move $c Verify --user-asked >/dev/null 2>&1 || $B move $c Verify >/dev/null
  printf '%s\t%s\tcap\n' $c $(( $(date +%s) - 1000 + k )) >> "$BOARD_QA"
done
set -- $ids; b1=$1; b3=$3; b4=$4; b5=$5
python3 - "$T/qc12.calls" <<'PY'
import sys,time
n=int(time.time())
rows=["%d\tw\tissue close\t-\t?" % (n-60) for _ in range(300)]
rows+=["%d\tw\tproject item-edit\t-\t?" % (n-60) for _ in range(91)]
rows+=["%d\tw\tissue close\t-\t?" % (n-3700) for _ in range(50)]
rows+=["%d\tw\tissue view\t-\t?" % (n-60) for _ in range(99)]
open(sys.argv[1],"w").write("\n".join(rows)+"\n")
PY
out=$(env -u QA_CLOSE_PER_HOUR QA_CALLS_LOG=$T/qc12.calls $B qa-close 2>&1); rc=$?
check "QC12 write budget 400, 391 used: 3 close, 2 stay due, cap line" '[ $rc -eq 0 ] && [ "$(state $b1)" = CLOSED ] && [ "$(state $b3)" = CLOSED ] && [ "$(state $b4)" = OPEN ] && grep -q "^$b5	" "$BOARD_QA" && [[ "$out" == *"qa-close: 2 left for later (cap)"* ]]'
# the fake gh does not log; the real one does: add the 3 closes' 9 writes
python3 -c 'import sys,time; open(sys.argv[1],"a").write("".join("%d\tw\tissue close\t-\t?\n" % time.time() for _ in range(9)))' "$T/qc12.calls"
out=$(env -u QA_CLOSE_PER_HOUR QA_CALLS_LOG=$T/qc12.calls $B qa-close 2>&1)
check "QC12b budget still used up: nothing more closed" '[ "$(state $b4)" = OPEN ] && [[ "$out" == *"qa-close: 2 left for later (cap)"* ]]'
cp "$T/qc11.state" "$STATE"; cp "$T/qc11.qa" "$BOARD_QA"; cp "$T/qc11.cl" "$BOARD_QA.closes"
n=$($B add Queued "Reflection: q" | grep -o '#[0-9]*' | head -1 | tr -d '#')
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s["issues"][sys.argv[2]]["body"]="Approve?\n\n<!-- ask: yes|no -->"; json.dump(s,open(sys.argv[1],"w"))' "$STATE" "$n"
out=$($B move "$n" "Waiting on user" 2>&1); rc=$?
check "46 question only in the issue body, no comments: accepted" '[ $rc -eq 0 ]'
icomment "$n" "No thanks"
out=$($B lint 2>&1)
check "47 body question answered by a comment: lint flags it" '[[ "$out" == *"#$n in [Waiting on user] but asks nothing open"* ]]'
# #224: board add --label (run-health-checks opens P1 cards)
out=$($B add Queued "P1 health: disk failing" "why" --label P1 2>&1); rc=$?
check "48 add --label P1: issue created with by-claude and P1" '[ $rc -eq 0 ] && [[ "$out" == "Queued: #"*" P1 health: disk failing" ]] && calls | grep "^issue create" | tail -1 | grep -q -- "--label by-claude --label P1 --body \[L4\] why"'
# #412: new issues start with the opener's level tag
out=$(CLAUDE_AGENT=claude4 $B add Queued "T3" "why" 2>&1)
check "50 add as claude4: body starts [L3 claude4]" 'calls | grep "^issue create" | tail -1 | grep -q -- "--body \[L3 claude4\] why"'
out=$(BOARD_AS=L2 $B add Queued "T2" 2>&1)
check "51 BOARD_AS=L2 and no body: [L2] (added by Claude)" 'calls | grep "^issue create" | tail -1 | grep -q -- "--body \[L2\] (added by Claude)"'
out=$(BOARD_AS=L9 CLAUDE_AGENT=claude $B add Queued "T4" 2>&1)
check "52 bad BOARD_AS ignored: manager [L4]" 'calls | grep "^issue create" | tail -1 | grep -q -- "--body \[L4\] (added"'
# #414: `board tag` prints the tag scripts put on issue bodies (no gh, no config)
out=$(CLAUDE_AGENT=claude4 $B tag 2>&1)
check "53 tag as claude4: [L3 claude4]" '[ "$out" = "[L3 claude4]" ]'
out=$(BOARD_AS=L2 $B tag 2>&1)
check "54 tag with BOARD_AS=L2: [L2]" '[ "$out" = "[L2]" ]'
out=$($B tag extra 2>&1); rc=$?
check "55 tag with an extra argument: usage, rc 2" '[ $rc -eq 2 ]'
# #421: board tag LEVEL SERVICE prints the comment tag, bad shapes refused
out=$($B tag L2 support 2>&1)
check "55a tag L2 support: [L2 support] (#421)" '[ "$out" = "[L2 support]" ]'
out=$($B tag L4 router 2>&1)
check "55b tag L4 router: [L4 router]" '[ "$out" = "[L4 router]" ]'
bad=0; for w in "L5 x" "L2 Up" "L2 a;b" "l2 x" "L2 "; do read -ra a <<<"$w"; $B tag "${a[@]}" >/dev/null 2>&1; [ $? -eq 2 ] || bad=1; done
$B tag L2 "a b" >/dev/null 2>&1; [ $? -eq 2 ] || bad=1
check "55c tag with a bad level or service: rc 2" '[ $bad = 0 ]'
# #434: monitoring scripts post as [L4 MODULE], never [claude]; each
# TAG must be what `board tag L4 MODULE` prints (readers accept it)
M=$(cd "$(dirname "$0")/.." && pwd)/modules
bad=""
for f in monitoring/ssh-login-alert/post-ssh-logins.py monitoring/vpn-login-alert/post-vpn-logins.py monitoring/security-digest/post-security-digest.py monitoring/token-inventory/check-token-inventory.py monitoring/heartbeat/check-heartbeat.py monitoring/heartbeat/check-manager-session.py claude/usage/report-claude-usage.py; do
  m=$(basename "$(dirname "$f")")
  [ "$(sed -n 's/^TAG = "\(.*\)".*/\1/p' "$M/$f")" = "$($B tag L4 "$m")" ] || bad="$bad $f"
  ! grep -q '\[claude\]' "$M/$f" || bad="$bad $f:[claude]"
done
h=$M/monitoring/health-checks/run-health-checks.py
grep -qx 'BOARD_AS = "L4 health-checks"' "$h" && ! grep -q '\[claude\]' "$h" || bad="$bad $h"
check "55d monitoring scripts post as [L4 MODULE] (#434)" '[ -z "$bad" ]'
out=$($B add Queued "t" --label 2>&1); rc=$?
check "49 add --label without a value: usage, no issue" '[ $rc -ne 0 ] && ! calls | grep "^issue create" | tail -1 | grep -q -- "--title t "'
# #347: snapshot keeps the worker-ok tag through add and moves
# #456: p0-of-N label missing -> created once, then the issue
out=$($B add Queued "sub 1" --label worker-ok --label p0-of-9 2>&1); rc=$?
out2=$($B add Queued "sub 2" --label p0-of-9 2>&1); rc2=$?
check "51L missing p0-of-9: created, 2nd add sees it exists, both issues made (#456)" '[ $rc -eq 0 ] && [ $rc2 -eq 0 ] && python3 -c "import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"labels\"]==[\"p0-of-9\"] else 1)" "$STATE"'
out=$(FAKE_LABEL_FAIL=1 $B add Queued "sub 3" --label p0-of-8 2>&1); rc=$?
check "51M other label-create error: stops, no issue (#456)" '[ $rc -ne 0 ] && [[ "$out" == *"label create p0-of-8 failed"* ]] && ! calls | grep "^issue create" | tail -1 | grep -q "sub 3"'
# #3444: by-claude label created once per repo (STATE_DIR marker)
bc() { calls | grep -c "^label create by-claude" || true; }
SD=$T/sd3444; mkdir -p "$SD"; n0=$(bc)
STATE_DIR=$SD $B add Queued "bc 1" >/dev/null 2>&1; STATE_DIR=$SD $B add Queued "bc 2" >/dev/null 2>&1
check "51P two adds, one STATE_DIR: one label create by-claude (#3444)" '[ $(( $(bc) - n0 )) -eq 1 ]'
mkdir -p "$SD.e"; n0=$(bc); STATE_DIR=$SD.e $B add Queued "bc 3" >/dev/null 2>&1
check "51Q empty STATE_DIR: label create by-claude again (#3444)" '[ $(( $(bc) - n0 )) -eq 1 ]'
mkdir -p "$SD.f"; out=$(STATE_DIR=$SD.f FAKE_BYCLAUDE_FAIL=1 $B add Queued "bc 4" 2>&1); rc=$?
check "51R failed by-claude create: exit, no marker (#3444)" '[ $rc -ne 0 ] && [ -z "$(ls -A "$SD.f")" ]'
out=$(STATE_DIR=$SD $B add Queued "pin sub" --label assign-of-20 2>&1); rc=$?
check "51S --label assign-of-20: one label create assign-of-20 before the issue create (#3444)" '[ $rc -eq 0 ] && [ "$(calls | grep -c "^label create assign-of-20")" -eq 1 ] && calls | grep -E "^(label create assign-of-20|issue create)" | tail -2 | head -1 | grep -q "^label create assign-of-20"'
# #3573: p0-of-N / assign-of-N labels created once per repo (marker)
lc() { calls | grep -c "^label create $1" || true; }
SL=$T/sd3573; mkdir -p "$SL"; n0=$(lc p0-of-8)
STATE_DIR=$SL $B add Queued "lm 1" --label p0-of-8 >/dev/null 2>&1; STATE_DIR=$SL $B add Queued "lm 2" --label p0-of-8 >/dev/null 2>&1
check "51T two adds p0-of-8, one STATE_DIR: one label create (#3573)" '[ $(( $(lc p0-of-8) - n0 )) -eq 1 ]'
n0=$(lc assign-of-20)
STATE_DIR=$SL $B add Queued "lm 3" --label assign-of-20 >/dev/null 2>&1; STATE_DIR=$SL $B add Queued "lm 4" --label assign-of-20 >/dev/null 2>&1
check "51U two adds assign-of-20, one STATE_DIR: one label create (#3573)" '[ $(( $(lc assign-of-20) - n0 )) -eq 1 ]'
mkdir -p "$SL.e"; n0=$(lc p0-of-8); STATE_DIR=$SL.e $B add Queued "lm 5" --label p0-of-8 >/dev/null 2>&1
check "51V empty STATE_DIR: label create again (#3573)" '[ $(( $(lc p0-of-8) - n0 )) -eq 1 ]'
check "51W already-exists answer wrote a marker; next add: no create (#3573)" 'ls "$SL.e" | grep -q "^label-p0-of-8\."'
n0=$(lc p0-of-8); STATE_DIR=$SL.e $B add Queued "lm 6" --label p0-of-8 >/dev/null 2>&1
check "51X marker present: no create (#3573)" '[ $(( $(lc p0-of-8) - n0 )) -eq 0 ]'
mkdir -p "$SL.f"; out=$(STATE_DIR=$SL.f FAKE_LABEL_FAIL=1 $B add Queued "lm 7" --label p0-of-7 2>&1); rc=$?
check "51Y other label error: exit, no p0-of-7 marker (#3573)" '[ $rc -ne 0 ] && ! ls "$SL.f" | grep -q "^label-p0-of-7\."'
out=$($B add Queued "worker job" --label worker-ok 2>&1)
wn=$(echo "$out" | sed -n 's/^Queued: #\([0-9]*\) .*/\1/p')
check "50s add --label worker-ok: snapshot tagged" '[ -n "$wn" ] && grep -qx "#$wn \[Queued\] worker job {worker-ok}" "$T/snap"'
out=$($B focus "$wn" 2>&1)
check "51s move (focus) keeps worker-ok, adds owner (#423)" 'grep -qx "#$wn \[Now\] worker job {claude} {worker-ok}" "$T/snap"'
# #385: a p0-of-N label becomes a {p0-of-N} snapshot tag
out=$($B add Queued "p0 sub" --label worker-ok --label p0-of-7 --label p0-of-x 2>&1)
pn=$(printf '%s' "$out" | grep -o '#[0-9]*' | head -1 | tr -d '#')
check "51p add --label p0-of-7: snapshot tagged {p0-of-7}, bad label not (#385)" '[ -n "$pn" ] && grep -qx "#$pn \[Queued\] p0 sub {worker-ok} {p0-of-7}" "$T/snap"'
# #396: verify needs How-to-test steps; they go out via secretary say.
printf '#!/bin/sh\necho "$*" > "%s/say.args"\ncat "$4" > "%s/say.body"\n[ -n "$FAKE_SAY_ERR" ] && echo "$FAKE_SAY_ERR" >&2\n[ -z "$FAKE_SAY_FAIL" ]\n' "$T" "$T" > "$T/secretary"; chmod +x "$T/secretary"
export SECRETARY=$T/secretary
$B move 91 Queued >/dev/null; : > "$BOARD_QA"
out=$($B verify 91 2>&1); rc=$?
check "V1 verify without steps: exit 2, clear error, card unmoved (#396)" '[ $rc -eq 2 ] && [[ "$out" == *"no test steps"* ]] && ! $B list Verify | grep -q "^#91 " && [ ! -s "$BOARD_QA" ]'
printf 'Open the app.\nYou see X.\n' > "$T/steps.txt"
out=$($B verify 91 note --test "$T/steps.txt" 2>&1); rc=$?
check "V2 verify --test: steps posted with ok|problem ask, card -> Verify (#396)" '[ $rc -eq 0 ] && grep -q "^say OWNER/REPO#91 -F " "$T/say.args" && grep -q "^How to test #91:" "$T/say.body" && grep -q "You see X" "$T/say.body" && grep -q "<!-- ask: ok|problem -->" "$T/say.body" && $B list Verify | grep -q "^#91 "'
$B move 91 Queued >/dev/null
out=$($B verify 91 --test-text "How to test: tap Y. <!-- ask: yes|no -->" 2>&1); rc=$?
check "V3 own heading and ask marker are kept, not doubled" '[ $rc -eq 0 ] && [ "$(grep -c "How to test" "$T/say.body")" = 1 ] && [ "$(grep -c "<!-- ask:" "$T/say.body")" = 1 ]'
$B move 91 Queued >/dev/null
out=$(FAKE_SAY_FAIL=1 $B verify 91 --test-text "tap Y" 2>&1); rc=$?
check "V4 secretary refuses the text: exit 2, card NOT moved" '[ $rc -eq 2 ] && ! $B list Verify | grep -q "^#91 "'
out=$($B verify 91 --test /nonexistent/x 2>&1); rc=$?
check "V5 unreadable --test file: exit 2" '[ $rc -eq 2 ]'
out=$($B verify 91 --test-text "   " 2>&1); rc=$?
check "V6 blank steps count as none: exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"no test steps"* ]]'
# #637: PR-body steps carry the attribution footer and the worker's own Tap ok.
printf 'Open the app.\nYou see X.\n\nTap ok if it works, problem if not.\n\n---\n\U0001F916 Generated with [Claude Code](https://claude.com/claude-code)\nCo-Authored-By: Someone <a@b.c>\n' > "$T/pr.txt"
out=$($B verify 91 --test "$T/pr.txt" 2>&1); rc=$?
check "V7 PR footer and worker Tap-ok dropped, one ask line kept (#637)" '[ $rc -eq 0 ] && grep -q "You see X" "$T/say.body" && ! grep -qi "generated with\|co-authored" "$T/say.body" && [ "$(grep -c "Tap ok if it works" "$T/say.body")" = 1 ] && ! grep -q -- "^---" "$T/say.body"'
out=$($B verify 91 --bogus 2>&1); rc=$?
check "V7 unknown flag: usage, exit 2" '[ $rc -eq 2 ]'
# #410: block = label + reason + {blocked} in the snapshot at once,
# so the Stop hook stops listing the card (no 15 min wait).
H=$ROOT/modules/claude/continuous-work/keep-working-on-stop.py
hook_mine() { python3 -I -c 'import importlib.util as u,sys; s=u.spec_from_file_location("h",sys.argv[1]); h=u.module_from_spec(s); s.loader.exec_module(h); print(" ".join(l.split()[0] for l in h.split_worker(open(sys.argv[2]).read().splitlines())[0] if "[Queued]" in l))' "$H" "$T/snap"; }
$B move 91 Queued >/dev/null
check "K0 before: hook lists #91 as manager work" '[[ " $(hook_mine) " == *" #91 "* ]]'
out=$($B block 91 2>&1); rc=$?
check "K1 block without why: usage, exit 2, no label" '[ $rc -eq 2 ] && [ -z "$(labels 91)" ]'
out=$($B block 91 "  " 2>&1); rc=$?
check "K2 blank why: exit 2, no label" '[ $rc -eq 2 ] && [ -z "$(labels 91)" ]'
out=$(FAKE_SAY_FAIL=1 $B block 91 "waits on PR 5" 2>&1); rc=$?
check "K3 secretary refuses: exit 2, no label, snapshot untouched" '[ $rc -eq 2 ] && [ -z "$(labels 91)" ] && ! grep -q "^#91 .*{blocked}" "$T/snap"'
others=$(grep -v "^#91 " "$T/snap")
out=$($B block "#91" "waits on  PR 5" 2>&1); rc=$?
check "K4 block: label, reason posted, snapshot tagged (#410)" '[ $rc -eq 0 ] && [ "$out" = "#91 blocked: waits on PR 5" ] && [ "$(labels 91)" = blocked ] && grep -q "^say OWNER/REPO#91 -F " "$T/say.args" && grep -qx "Blocked: waits on PR 5" "$T/say.body" && grep -qx "#91 \[Queued\] .* {blocked}" "$T/snap"'
check "K5 after: hook no longer lists #91 (#410)" '[[ " $(hook_mine) " != *" #91 "* ]]'
$B block 91 "again" >/dev/null 2>&1
check "K6 block twice: one {blocked} tag" '[ "$(grep "^#91 " "$T/snap" | grep -o "{blocked}" | wc -l)" = 1 ]'
check "K7 other snapshot lines unchanged" '[ -n "$others" ] && [ "$(grep -v "^#91 " "$T/snap")" = "$others" ]'
# #423: every snapshot update writes the full tag set from GitHub
# (Agent + labels), so a move cannot hand a card back to the manager.
$B agent 91 claude2 >/dev/null
$B move 91 Verify >/dev/null; $B move 91 Queued >/dev/null
check "T1 move a blocked, owned card: line keeps both tags (#423)" 'grep -qx "#91 \[Queued\] .* {claude2} {blocked}" "$T/snap"'
check "T2 after the move: hook still skips #91 (#423)" '[[ " $(hook_mine) " != *" #91 "* ]]'
$B block 91 "still waits" >/dev/null 2>&1
check "T3 block after a move keeps {claude2} (#423)" 'grep -qx "#91 \[Queued\] .* {claude2} {blocked}" "$T/snap"'
sed -i "s/^#91 .*/#91 [Waiting on user] t {claude2} {blocked}/" "$T/snap"
snapshot_set_bare() { python3 -I -c 'import importlib.machinery as m,sys; b=m.SourceFileLoader("b",sys.argv[1]).load_module(); b.snapshot_set(91, "Queued")' "$ROOT/tools/board"; }
snapshot_set_bare
check "T4 no fresh labels (answered/news path): old tags kept (#423)" 'grep -qx "#91 \[Queued\] t {claude2} {blocked}" "$T/snap"'
sed -i "s/^#91 .*/#91 [Now] t {claude2} {p0-active}/" "$T/snap"; snapshot_set_bare
check "P1 no fresh labels, no P0 file: stale {p0-active} dropped (#589)" 'grep -qx "#91 \[Queued\] t {claude2}" "$T/snap"'
echo '{"card": 91}' > "$STATE_DIR/P0"; snapshot_set_bare; snapshot_set_bare; rm -f "$STATE_DIR/P0"
check "P2 no fresh labels, P0 is #91: tagged once (#589)" 'grep -qx "#91 \[Queued\] t {claude2} {p0-active}" "$T/snap"'
out=$($B add Queued "sync job" --label worker-ok 2>&1)
sn=$(echo "$out" | sed -n 's/^Queued: #\([0-9]*\) .*/\1/p')
sed -i "/^#$sn /d" "$T/snap"
out=$(BOARD_NOW="echo $sn claude2" $B sync-now 2>&1)
check "T5 sync-now: new card's line gets {owner} {worker-ok} (#423)" '[ -n "$sn" ] && grep -qx "#$sn \[Now\] sync job {claude2} {worker-ok}" "$T/snap"'
# #418: card bodies get the same path links as secretary comments
out=$(LINK_REPO=O/P $B add Queued "t56" "see wiki/lessons.md and \`tools/board\` now" 2>&1)
check "56 add: wiki/ and tools/ paths in the body become links" 'calls | grep "^issue create" | tail -1 | grep -qF -- "[wiki/lessons.md](https://github.com/O/P/blob/main/wiki/lessons.md) and [\`tools/board\`](https://github.com/O/P/blob/main/tools/board) now"'
out=$(LINK_REPO=O/P $B add Queued "t57" "no such wiki/nope.md here" 2>&1)
check "57 add: a path that is not in the checkout stays plain" 'calls | grep "^issue create" | tail -1 | grep -qF -- "--body [L4] no such wiki/nope.md here"'
out=$($B add Queued "t58" "see wiki/lessons.md" 2>&1)
check "58 add: LINK_REPO empty -> body unchanged" 'calls | grep "^issue create" | tail -1 | grep -qF -- "--body [L4] see wiki/lessons.md"'
out=$(echo "see wiki/lessons.md" | LINK_REPO=O/P python3 -I "$ROOT/tools/link_paths.py")
check "59 link_paths filter (deploy-main uses it)" '[ "$out" = "see [wiki/lessons.md](https://github.com/O/P/blob/main/wiki/lessons.md)" ]'
