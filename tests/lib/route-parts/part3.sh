# shellcheck shell=bash
# Part 3 of test_route_cards_to_workers.sh, sourced by it (#1048): the whole file made
# the linter use 300+ MB. Same shell and variables; it sees
# each part alone, so SC2154 (unassigned variable) is off.
# shellcheck disable=SC2016,SC2034,SC2154
# #275: 3 workers, 3 worker-ok cards -> one distinct card each,
# top priority first; a 4th card waits (no double booking)
reset; cards "$(card 21 Queued 1 "$W")" "$(card 22 Queued 2 "$W")" "$(card 23 Queued 3 "$W")" "$(card 24 Queued 4 "$W")"
ROUTE_WORKERS="claude2 claude3 claude4" r
chk "M1 3 workers each get one card" '[[ $LOG == *"start claude2 21"* && $LOG == *"start claude3 22"* && $LOG == *"start claude4 23"* && $LOG != *" 24"* ]]'
chk "M2 3 rows running" '[ "$(rows)" = "21:claude2:running 22:claude3:running 23:claude4:running" ]'
ROUTE_WORKERS="claude2 claude3 claude4" r
chk "M3 second run: all busy, nothing new" '[ "$(grep -c "^start" "$T/log")" = 3 ]'

# D: a card with an open PR but no row (row lost) is adopted
reset; cards "$(card 31 Queued 1 "$W")" "$(card 32 Queued 2 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","fix":""}]' >"$T/prs/31"
r
chk "D1 open PR adopted as review, no 2nd run" '[[ $LOG != *"start claude2 31"* && $OUT == *"has open PR u/pull/9"* ]]'
chk "D2 worker takes the next card" '[[ $LOG == *"start claude2 32"* ]]'
chk "D3 rows: 31 review, 32 running" '[ "$(rows)" = "31:claude2:review 32:claude2:running" ]'
echo '[{"state":"CLOSED","url":"u/pull/8","fix":""}]' >"$T/prs/32"
reset; cards "$(card 33 Queued 1 "$W")"
echo '[{"state":"CLOSED","url":"u/pull/8","fix":""}]' >"$T/prs/33"; r
chk "D4 closed PR only -> normal start" '[[ $LOG == *"start claude2 33"* ]]'
# H: heartbeat for tools/worker-alarm (#275)
reset; rm -f "$HB"; cards "$(card 5 Now 3 "$W")"; r
chk "H1 no worker-ok card -> no-cards" '[ "$(hb)" = "no-cards " ]'
reset; cards "$(card 5 Queued 3 "$W")"; r
chk "H2 started -> busy" '[ "$(hb)" = "busy " ]'
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 1 "$W")"; touch "$T/start-fails"; r
chk "H3 all starts fail -> start-fails + cards" '[ "$(hb)" = "start-fails 6,5" ]'
reset; cards "$(card 5 Queued 3 "$W")"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "H4 limits high -> limits" '[ "$(hb)" = "limits " ]'
reset; cards "$(card 5 Queued 3 "$W")"; : >"$T/state/STOP-ALL"; r; rm -f "$T/state/STOP-ALL"
chk "H5 STOP-ALL -> stop-all" '[ "$(hb)" = "stop-all " ]'
reset; rm -f "$HB"; cards "$(card 5 Queued 3 "$W")"; r --dry-run
chk "H6 dry-run writes no heartbeat" '[ ! -e "$HB" ]'
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","fix":""}]' >"$T/prs/31"; r
chk "H7 only an adopted PR -> no-cards, not start-fails" '[ "$(hb)" = "no-cards " ]'
# #445: the idle line says why queued cards do not start
reset; cards "$(card 5 Queued 1 "$MGR")" "$(card 6 Queued 2 "$MGR")"; r
chk "W1 queued but manager-held: line names them" '[[ $OUT == *"claude2: idle, no startable card in Queued (Queued: #5 #6 manager)"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")" "$(card 7 Queued 2 "$MGR")"
ROUTE_WORKERS="claude5" r
chk "W2 hinted card: 'held back', manager one 'manager'" '[[ $OUT == *"(Queued: #7 manager; #5 held back"* ]]'
reset; cards "$(card 5 Now 1 "$W")"; r
chk "W3 nothing queued: no suffix" '[[ $OUT == *"no startable card in Queued"* && $OUT != *"(Queued:"* ]]'
# #1384: cards skipped for a routes row are counted by state
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Queued 2 "$W")" "$(card 7 Queued 3 "$W")"
python3 -I -c 'import sqlite3,sys,os
c=sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE IF NOT EXISTS routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT)")
c.executemany("INSERT INTO routes VALUES (?,?,1,%d,?,NULL)" % int(sys.argv[2]),[(5,"x","review"),(6,"x","review"),(7,"y","review")])
c.commit()' "$T/routes.db" $$
for n in 5 6 7; do echo '[{"state":"OPEN","url":"u/pull/9","fix":""}]' >"$T/prs/$n"; done
r
chk "W4 review rows counted in idle line" '[[ $OUT == *"(Queued: 3 have open PR (review))"* ]]'
# #445: blocked cards do not start; unblock-cards output lifts the label
reset; cards "$(card 5 Queued 1 "$BL")"; r
chk "W4 blocked card is not started; line names it" '[[ $LOG != *"start claude2 5"* && $OUT == *"(Queued: #5 blocked)"* ]]'
reset; echo "#5: unblocked (#3 done)" >"$T/unblock-out"; cards "$(card 5 Queued 1 "$BL")"; r
chk "W5 unblock step ran and the card starts in the same tick" '[ -s "$T/unblock.log" ] && [[ $LOG == *"start claude2 5"* ]]'
rm -f "$T/unblock-out"
reset; cards "$(card 5 Queued 1 "$BL")"; r --dry-run
chk "W6 dry-run passes --dry-run to unblock" 'grep -q -- "unblock --dry-run" "$T/unblock.log"'
reset; ROUTE_UNBLOCK=off r
chk "W7 ROUTE_UNBLOCK=off skips the step" '[ ! -s "$T/unblock.log" ]'
# #312: heartbeat "review" = PRs waiting for the manager
rv() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
print(" ".join("%s:%s:%s" % (x["card"], x["pr"], x["since"] > 0) for x in d["review"]))' "$HB"; }
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":""}]' >"$T/prs/31"; r; r
chk "H8 green PR in review -> listed" '[ "$(rv)" = "31:u/pull/9:True" ]'
s1=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["review"][0]["since"])' "$HB")
sql "update waits set since=since-600"; r
s2=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["review"][0]["since"])' "$HB")
chk "H9 since kept across runs" '[ "$s2" = $((s1 - 600)) ]'
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"","pending":true}]' >"$T/prs/31"; r
chk "H10 CI pending -> not listed" '[ -z "$(rv)" ]'
cards "$(card 31 "Waiting on user" 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":""}]' >"$T/prs/31"; r
chk "H11 card Waiting on user -> not listed" '[ -z "$(rv)" ]'
cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"ci: lint"}]' >"$T/prs/31"; r
chk "H12 red PR -> fix run, not listed" '[ -z "$(rv)" ]'
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":""}]' >"$T/prs/31"; r; r
echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "H13 limits high -> still listed" '[ "$(rv)" = "31:u/pull/9:True" ]'
# #650: heartbeat "routes" = the routes table; user = last auto-review needs-main-review
rt() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
print(" ".join("%s:%s:%s:%s" % (x["card"], x["worker"], x["state"], x["user"]) for x in d["routes"]))' "$HB"; }
chk "H13b review row listed in routes, user false" '[ "$(rt)" = "31:claude2:review:False" ]'
sql "insert into reviews(pr,head,card,at,rc,verdict) values('u/pull/9','h1',31,1,0,'needs-main-review')"; r
chk "H13c needs-main-review verdict -> user true (#650)" '[ "$(rt)" = "31:claude2:review:True" ]'
# #312: red PR whose fix runs are used up still needs the manager
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"ci: lint"}]' >"$T/prs/31"; r
sql "insert or replace into fixes(pr,card,n,noted,last,head) values('u/pull/9',31,2,1,0,'h1')"; r
chk "H14 red PR, fix runs used up -> listed" '[ "$(rv)" = "31:u/pull/9:True" ]'
# #344: manager asked for a change after the head commit -> the
# worker's turn: a fix run (same budget), not listed, no review
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"","changes":true}]' >"$T/prs/31"; r; r
chk "H15 change asked -> fix run, not listed, no review" '[[ $LOG == *"start claude2 31 --fix u/pull/9"* ]] && [ -z "$(rv)" ] && [[ $LOG != *review* ]] && [ "$(rows)" = "31:claude2:running" ]'
echo '[{"state":"OPEN","url":"u/pull/9","head":"h2","fix":"","changes":false}]' >"$T/prs/31"
rm -rf "$T/proc/431"; r; r
chk "H16 worker pushed after it -> listed again" '[ "$(rv)" = "31:u/pull/9:True" ]'
echo '[{"state":"OPEN","url":"u/pull/9","head":"h2","fix":"","changes":true}]' >"$T/prs/31"
sql "update fixes set n=2,head='h2'"; : >"$T/log"; r
chk "H17 change asked, budget used -> note, listed, no start" '[[ $LOG != *start* && $LOG == *"after 2 fix runs: change asked"* ]] && [ "$(rv)" = "31:u/pull/9:True" ]'
# #374: budget used, worker pushed h2 after the last run, manager
# then asks on h2 -> ONE extra run; never a second extra
sql "update fixes set head='h1',noted=1"; : >"$T/log"; r
chk "H17b new ask on new head, budget used -> extra run" '[[ $LOG == *"start claude2 31 --fix u/pull/9"* && $OUT == *"extra"* ]] && [ "$(fx)" = "3:0:h2" ]'
rm -rf "$T/proc/431"; r; : >"$T/log"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h3","fix":"","changes":true}]' >"$T/prs/31"; r
chk "H17c extra used -> no second extra, note, listed" '[[ $LOG != *start* && $LOG == *"after 3 fix runs"* ]] && [ "$(rv)" = "31:u/pull/9:True" ]'
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"ci: lint"}]' >"$T/prs/31"; r
sql "insert or replace into fixes(pr,card,n,noted,last,head) values('u/pull/9',31,2,1,0,'h0')"; : >"$T/log"; r
chk "H17d red PR, budget used, new head -> no extra" '[[ $LOG != *start* ]] && [ "$(rv)" = "31:u/pull/9:True" ]'
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h2","fix":"","changes":false}]' >"$T/prs/31"; r; rm -rf "$T/proc/431"; r; : >"$T/log"; r
chk "H18 no change asked, green -> no fix run" '[[ $LOG != *start* ]] && [ "$(rv)" = "31:u/pull/9:True" ]'
# 2026-12-14: a GitHub 504 in one PR lookup killed the whole tick
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"; touch "$T/prsfail-5"; : >"$T/log"; r
chk "L1 ended run, PR lookup fails -> rc 0, row kept" '[ $RC = 0 ] && [[ $OUT == *"PR lookup failed"* ]] && [ "$(rows)" = "5:claude2:running" ]'
rm -f "$T/prsfail-5"; echo '[{"state":"OPEN","url":"u12"}]' >"$T/prs/5"; r; touch "$T/prsfail-5"; : >"$T/log"; r
chk "L2 review row, PR lookup fails -> rc 0, row kept" '[ $RC = 0 ] && [ "$(rows)" = "5:claude2:review" ]'
reset; cards "$(card 6 Queued 1 "$W")" "$(card 7 Queued 3 "$W")"; touch "$T/prsfail-6"; r
chk "L3 start: lookup fails -> card skipped, next one starts" '[ $RC = 0 ] && [[ $OUT == *"#6: PR state unknown"* ]] && [[ $LOG != *"start claude2 6"* ]] && [[ $LOG == *"start claude2 7"* ]]'
# X (#333): endings that are not failures; skip done cards
end5() { reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
  printf '{"result":"%s"}' "$1" >"$T/out/5.out"; : >"$T/log"; r; }
end5 'FLAG USER: which domain name?'
chk "X1 FLAG USER -> unlabel, Waiting on user, no failure" '[[ $LOG == *"act unlabel 5"* && $LOG == *"act move 5 Waiting on user"* && $LOG != *"move 5 Queued"* && $LOG != *"without a PR"* ]] && [ -z "$(rows)" ] && [ -z "$(sql "select n from fails")" ]'
chk "X2 FLAG USER: flag row kind user, no direct ask" '[[ $LOG != *"act ask"* ]] && grep -q "\"kind\": \"user\".*which domain" "$T/state/flags.jsonl"'
touch "$T/gate-refuse"  # #2017: refused -> the old path
end5 'DONE ALREADY: merged in PR 60'; rm -f "$T/gate-refuse"
chk "X3 DONE ALREADY -> note, unlabel, not moved, no failure" '[[ $LOG == *"act note 5 claude2: DONE ALREADY: merged in PR 60"* && $LOG == *"act unlabel 5"* && $LOG != *"act move"* && $LOG != *"without a PR"* ]] && [ -z "$(rows)" ] && grep -q "\"kind\": \"done\"" "$T/state/flags.jsonl"'
end5 '**FLAG:** tests need root'
chk "X4 markdown bold FLAG still a flag" '[[ $LOG == *"move 5 Queued"* && $LOG != *"without a PR"* ]] && grep -q "\"kind\": \"flag\"" "$T/state/flags.jsonl"'
# #1416: "FLAG: can't do ... PR N" -> board block, not a failure
end5 'Stopped early.\nFLAG: can'"'"'t do: card needs PR 1133 merged first'
chk "X4a needs PR N -> Queued, block, no failure" '[[ $LOG == *"move 5 Queued"* && $LOG == *"act block 5 waits on PR 1133"* && $LOG == *"blocked on PR 1133 (worker flag)"* && $LOG != *"without a PR"* && $LOG != *unlabel* ]] && [ -z "$(rows)" ] && [ -z "$(sql "select n from fails")" ]'
end5 "FLAG: can't do: needs a decision from the user"
chk "X4b can't do, no PR number -> normal flag, no block" '[[ $LOG != *"act block"* && $LOG == *"act unlabel 5"* ]]'
end5 'Done. Merged PR 12 earlier.'
chk "X4c PR number but no FLAG -> normal failure, no block" '[[ $LOG != *"act block"* && $LOG == *"without a PR (failure 1"* ]]'
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"
echo '[{"state":"MERGED","url":"u/pull/60","merged":"2026-12-13T09:00:00Z"}]' >"$T/prs/5"; r
chk "X5 merged PR -> not started, flag, verify (#2019); next card starts" '[[ $LOG != *"start claude2 5"* && $LOG == *"act verify-merged 5 u/pull/60"* && $LOG != *"act unlabel 5"* && $LOG == *"act note 5 PR u/pull/60 for this card is merged: moved to Verify"* && $LOG == *"start claude2 6"* ]] && grep -q "\"card\": 5.*\"kind\": \"done\"" "$T/state/flags.jsonl"'
rm -rf "$T/proc"/*; sql "delete from routes"; cards "$(card 5 Queued 3 "$W")"; : >"$T/log"; r
chk "X6 re-labelled, same merged PR -> starts (manager override)" '[[ $LOG == *"start claude2 5"* && $LOG != *"unlabel"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"state":"MERGED","url":"u/pull/60"},{"state":"OPEN","url":"u/pull/61"}]' >"$T/prs/5"; r
chk "X7 merged + open PR -> adopted for review, no skip flag" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *unlabel* ]]'
reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"state":"MERGED","url":"u/pull/60"}]' >"$T/prs/5"; r --dry-run
chk "X8 dry-run: skip printed, nothing written" '[[ $OUT == *"already merged"* && $OUT == *"would verify-merged 5"* ]] && [ -z "$LOG" ] && [ ! -e "$T/state/flags.jsonl" ]'
# #4775: each hand-back path's real note makes the clock job skip the card
GB=$T/giveback-notes; : >"$GB"
gbnote() { grep '^act note 5 ' <<<"$LOG" | sed 's/^act note 5 //' >>"$GB"; }
touch "$T/gate-refuse"; end5 'DONE ALREADY: merged in PR 60'; rm -f "$T/gate-refuse"; gbnote
end5 '**FLAG:** tests need root'; gbnote
end5 'Done. Merged PR 12 earlier.'; gbnote
reset; cards "$(card 5 Queued 3 "$W")"
printf '{"t":1,"card":5,"kind":"flag","text":"FLAG: cant do: a"}\n{"t":2,"card":5,"kind":"flag","text":"FLAG: cant do: a"}\n' >"$SF"; r; gbnote
reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"state":"MERGED","url":"u/pull/60"}]' >"$T/prs/5"; touch "$T/actfail-verify-merged"; r; rm -f "$T/actfail-verify-merged"; gbnote
GJ=$T/giveback-job; mkdir -p "$GJ"
python3 -I -c 'import json,sys
L=[l.rstrip("\n") for l in open(sys.argv[1]) if l.strip()]
b=[{"number":i+1,"title":"c","body":"Plan: a","comments":[{"body":t}]} for i,t in enumerate(L)]
b.append({"number":99,"title":"control","body":"Plan: a","comments":[]})
json.dump(b,open(sys.argv[2],"w"))' "$GB" "$GJ/board.json"
printf '#!/bin/bash\ncat %s/board.json\n' "$GJ" >"$GJ/gh"
printf '#!/bin/bash\necho "$@" >>%s/acts\n' "$GJ" >"$GJ/act"; chmod +x "$GJ/gh" "$GJ/act"
OUT=$(GH="$GJ/gh" ROUTE_ACT="$GJ/act" BOARD_CONFIG=/nonexistent HOME="$GJ" "$D/modules/clock/user-jobs.d/free-specced-manager-cards" 2>&1)
chk "GB1 notes of all 5 hand-back paths were captured" '[ "$(wc -l <"$GB")" = 5 ] && [ "$(grep -c "\[handed back\]" "$GB")" = 5 ]'
chk "GB2 job skips every handed-back card, frees only the control" '[ "$(cat "$GJ/acts")" = "relabel 99" ]'
# Y: #343 Queued P0-P2 cards without worker-ok are named; old and
# ownerless ones go into the heartbeat "untriaged" (Stop hook)
SEEN=$T/state/untriaged-seen.json
ut() { python3 -I -c 'import json,sys
print(sorted(x["card"] for x in json.load(open(sys.argv[1]))["untriaged"]))' "$HB"; }
agent() { printf '{"number":%s,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":["manager"],"agent":"claude"}' "$1"; }
reset; rm -f "$SEEN"; cards "$(card 7 Queued 1 "$MGR")" "$(card 8 Queued 2 "")" "$(card 9 Queued 3 "$MGR")"
r
chk "Y1 P1 manager card: held line; unlabelled P2 and P3 manager not named" '[[ $OUT == *"#7 P1 held: manager label"* && $OUT != *"#8 P"* && $OUT != *"#9 P"* ]]'
chk "Y2 first seen now: not yet in the heartbeat" '[ "$(ut)" = "[]" ] && [ -e "$SEEN" ]'
echo "{\"7\": $(( $(date +%s) - 700 ))}" >"$SEEN"; r
chk "Y3 seen 11+ min: in the heartbeat" '[ "$(ut)" = "[7]" ]'
cards "$(card 7 Queued 1 "")"; r
chk "Y4 manager label removed: gone from the heartbeat and the seen file" '[ "$(ut)" = "[]" ] && [[ $OUT != *"#7 P1"* ]] && [ "$(cat "$SEEN")" = "{}" ]'
echo "{\"7\": $(( $(date +%s) - 700 ))}" >"$SEEN"; cards "$(agent 7)"; r
chk "Y5 owner tag (Agent field): named in output, not in the heartbeat" '[[ $OUT == *"#7 P1 held"* ]] && [ "$(ut)" = "[]" ]'
echo "{\"7\": $(( $(date +%s) - 700 ))}" >"$SEEN"; cards "$(card 7 Queued 1 "$MGR")" "$(card 6 Waiting 1 "$MGR")" "$(card 5 Queued 1 "$MGR" CLOSED)"; r --dry-run
chk "Y6 dry-run: line printed, seen file and heartbeat untouched; other statuses ignored" '[[ $OUT == *"#7 P1 held"* && $OUT != *"#6 P"* && $OUT != *"#5 P"* ]] && grep -q "\"7\": " "$SEEN" && [ "$(ut)" = "[]" ]'
# S: #403 a worker in no-cards for STARVE_MIN min goes into "starved"
sv() { python3 -I -c 'import json,sys
print(" ".join(x["worker"] for x in json.load(open(sys.argv[1]))["starved"]))' "$HB"; }
sage() { echo "{\"claude2\": $(( $(date +%s) - $1 ))}" >"$SS"; }
reset; rm -f "$SS"; cards "$(card 5 Now 3 "$W")"; r
chk "S1 first no-cards tick: clock starts, not starved" '[ -z "$(sv)" ] && [ -e "$SS" ]'
sage 240; r
chk "S2 no-cards 4 min: not starved" '[ -z "$(sv)" ]'
sage 360; r
chk "S3 no-cards 6 min: claude2 starved" '[ "$(sv)" = claude2 ]'
sage 360; r --dry-run; cp "$SS" "$T/ss.dry"
chk "S4 dry-run: seen file untouched" 'grep -q "claude2" "$T/ss.dry" && [ "$(sv)" = claude2 ]'
sage 360; cards "$(card 5 Queued 3 "$W")"; r
chk "S5 worker busy again: cleared, clock gone" '[ -z "$(sv)" ] && [ "$(cat "$SS")" = "{}" ]'
# #953 a starved worker + nothing queued: file standing work once
cat >"$T/bin/standing" <<'XEOF'
#!/bin/bash
echo "standing $* open=$STANDING_OPEN" >>"$RT/log"; echo "filed x: Queued: #900 Job"
XEOF
chmod +x "$T/bin/standing"; export ROUTE_STANDING_CMD=$T/bin/standing
# #1083: fake planner (never the real one); logs its call
cat >"$T/bin/planner" <<'XEOF'
#!/bin/bash
echo "planner $*" >>"$RT/log"; echo "added plan-x-1"
XEOF
chmod +x "$T/bin/planner"; export ROUTE_PLANNER_CMD=$T/bin/planner
sage 360; reset; cards "$(card 5 Now 3 "$W")"; r
chk "ST1 starved, nothing queued: standing tool called once with --apply" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ]'
sage 240; reset; cards "$(card 5 Now 3 "$W")"; r
chk "ST2 not starved yet, queue empty: buffer files 1 (#1272)" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ]'
sage 360; reset; cards "$(card 5 Now 3 "$W")"; r --dry-run
chk "ST3 dry run: not called" '[[ $LOG != *standing* ]]'
# #994: the gate is the starved verdict only; blocked cards and parents no longer hide it
sage 360; reset; cards "$(card 5 Now 3 "$W")" "$(card 6 Queued 3 "$W,\"blocked\"")"; r
chk "ST4 a blocked worker-ok card is Queued: still called, journal says filed #900" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ] && grep -q "standing: filed #900" "$WL"'
# the 2026-12-17 board: 828 and 843 blocked, 867 a parent with an open sub-card, starved worker
sage 360; reset; cards "$(card 828 Queued 3 "$W,\"blocked\"")" "$(card 843 Queued 3 "$W,\"blocked\"")" "$(tcard 867 Queued 3 "$W" OPEN "Parent")" "$(tcard 870 Queued 3 "$W,\"blocked\"" OPEN "Phase (part of #867)")"; r
chk "ST5 the 2026-12-17 board: a standing card is filed, one journal line" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ] && [ "$(grep -c "standing: filed #900" "$WL")" = 1 ]'
sage 360; reset; cards "$(card 5 Now 3 "$W")" "$(card 6 Queued 3 "$MGR")"; r
chk "ST6 a card held for the manager (E/F), starved worker: filed" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ]'
sage 360; reset; cards "$(card 5 Now 3 "$W")"; printf '{"card":5,"old":1,"who":"u","when":%s}' "$(date +%s)" >"$STATE_DIR/P0"; r
chk "ST7 P0 on: standing tool not called" '[[ $LOG != *"standing --apply"* ]]'
rm -f "$STATE_DIR/P0"
sage 360; reset; cards "$(card 5 Now 3 "$W")" "$(card 77 Queued 3 "$W,\"blocked\"")" "$(card 78 Done 3 "$W" CLOSED)"; r
chk "ST8 router hands the tool the open card numbers (dedup input), not closed ones" '[[ $LOG == *"standing --apply open=5,77"* ]]'
cat >"$T/bin/standing-skip" <<'XEOF'
#!/bin/bash
echo "open card of the same job"
XEOF
chmod +x "$T/bin/standing-skip"
sage 360; reset; cards "$(card 5 Now 3 "$W")"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "ST9 tool skips: journal says skip with the reason" 'grep -q "standing: skip (open card of the same job)" "$WL"'
# #998: one card per starved worker, not one per run
cat >"$T/bin/standing-n" <<'XEOF'
#!/bin/bash
echo "standing $*" >>"$RT/log"
n=$(cat "$RT/n" 2>/dev/null || echo 0); n=$((n+1)); echo $n >"$RT/n"
if [ "$n" -le "${STANDING_DUE:-99}" ]; then echo "filed x: Queued: #$((900+n)) Job"
else echo "nothing due"; fi
XEOF
chmod +x "$T/bin/standing-n"
sage3() { echo "{\"claude2\": $1, \"claude3\": $1, \"claude4\": $1}" >"$SS"; }
S3="$(( $(date +%s) - 360 ))"
sage3 "$S3"; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; ROUTE_WORKERS="claude2 claude3 claude4" ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "ST10 3 starved, plenty due: 3 filings, 3 journal lines" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 3 ] && [ "$(grep -c "standing: filed #90[123]" "$WL")" = 3 ]'
sage3 "$S3"; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=1 ROUTE_WORKERS="claude2 claude3 claude4" ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "ST11 only 1 due: stops at 'nothing due' (2 calls, planner, 1 retry), 1 filed" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 3 ] && [ "$(grep -c "standing: filed" "$WL")" = 1 ] && grep -q "standing: skip (nothing due)" "$WL"'
sage 360; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "ST12 1 starved worker: exactly 1 filing" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ]'
# #1083 (decision 0099): starved + nothing due -> planner once, then the filer again
sage 360; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=0 ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "PL1 starved, nothing due: planner once with --apply --starved, filer asked again" '[ "$(grep -c "^planner --apply --starved$" <<<"$LOG")" = 1 ] && [ "$(grep -c "^standing --apply" <<<"$LOG")" = 2 ]'
sage 360; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; r
chk "PL2 starved, a card was due: planner not called" '[[ $LOG != *planner* ]]'
sage3 "$S3"; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=0 ROUTE_WORKERS="claude2 claude3 claude4" ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "PL3 3 starved, nothing due: still ONE planner call per run" '[ "$(grep -c "^planner " <<<"$LOG")" = 1 ]'
sage 240; reset; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=0 ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "PL4 not starved: planner keeps its cooldown (no --starved)" '[[ $LOG != *"--starved"* ]] && [ "$(grep -c "^planner --apply$" <<<"$LOG")" = 1 ]'
cat >"$T/bin/planner-fail" <<'XEOF'
#!/bin/bash
exit 1
XEOF
chmod +x "$T/bin/planner-fail"
sage 360; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=0 ROUTE_PLANNER_CMD=$T/bin/planner-fail ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "PL5 planner fails: router goes on (journal says skip), no crash" 'grep -q "standing: skip" "$WL"'
cat >"$T/bin/standing-seq" <<'XEOF'
#!/bin/bash
echo "standing $*" >>"$RT/log"
n=$(cat "$RT/n" 2>/dev/null || echo 0); n=$((n+1)); echo $n >"$RT/n"
if [ "$n" = 2 ]; then echo "filed x: Queued: #950 Job"; else echo "nothing due"; fi
XEOF
chmod +x "$T/bin/standing-seq"
sage3 "$S3"; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; ROUTE_WORKERS="claude2 claude3 claude4" ROUTE_STANDING_CMD=$T/bin/standing-seq r
chk "PL6 nothing due, planner, filed, then nothing due again: planner NOT called twice" '[ "$(grep -c "^planner " <<<"$LOG")" = 1 ] && [ "$(grep -c "^standing --apply" <<<"$LOG")" = 3 ]'
# #997 (#976 phase 3): starved 30+ min and nothing filed -> one alert
AL=$RT/sec.log; AM=$STATE_DIR/refill-alarm
al() { grep -c "add-local alert Queue refill failed" "$AL" 2>/dev/null || true; }
sage 1860; reset; rm -f "$AL" "$AM"; cards "$(card 5 Now 3 "$W")"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL1 starved 31 min, nothing due: one alert naming why" '[ "$(al)" = 1 ] && grep -q "Queue refill failed: skip (open card of the same job)" "$AL"'
sage 1920; reset; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL2 next run, still starved: no second alert" '[ "$(al)" = 1 ]'
sage 1980; reset; r
chk "AL3 filer files again: marker gone" '[ ! -e "$AM" ]'
sage 1860; reset; rm -f "$AL"; cards "$(card 5 Now 3 "$W")"; : >"$STATE_DIR/STOP-ALL"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL4 stop-all: no alert" '[ ! -e "$AL" ]'
rm -f "$STATE_DIR/STOP-ALL" "$AM"
sage 1200; reset; rm -f "$AL"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL5 starved only 20 min: no alert" '[ ! -e "$AL" ]'
sage 1860; reset; rm -f "$AL" "$AM"; : >"$RT/board-fails"; cat >"$T/bin/standing-err" <<'XEOF'
#!/bin/bash
exit 3
XEOF
chmod +x "$T/bin/standing-err"; ROUTE_STANDING_CMD=$T/bin/standing-err r; rm -f "$RT/board-fails"
chk "AL6 filer fails (board add error): alert too" '[ "$(al)" = 1 ]'
# AL7: 3 workers starved 31 min, 1 filing then "nothing due": filed_any -> no alert
S31="$(( $(date +%s) - 1860 ))"
sage3 "$S31"; reset; rm -f "$AL" "$AM" "$T/n"; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=1 ROUTE_WORKERS="claude2 claude3 claude4" ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "AL7 filed once then nothing due: no alert" '[ ! -e "$AL" ] && [ ! -e "$AM" ]'
sage 1860; reset; rm -f "$AL" "$AM"; cards "$(card 5 Now 3 "$W")"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL8 alert text: fix the cause, hand filing only a stopgap" 'grep -q "fix the cause" "$AL" && grep -q "only as a stopgap" "$AL" && ! grep -q "Refill the queue by hand" "$AL"'
rm -f "$AM"
# Z: #365 a raising step must not stop the later ones. The driver
# imports the script, makes one step raise and logs which ran.
cat >"$T/drive.py" <<'EOF2'
import importlib.machinery as m, importlib.util as u, sys
fail, path = sys.argv[1], sys.argv[2]
sp = u.spec_from_loader("rt", m.SourceFileLoader("rt", path))
rt = u.module_from_spec(sp); sp.loader.exec_module(rt)
ran = []
def wrap(o, n, label):
    f = getattr(o, n)
    def g(*a, **k):
        ran.append(label)
        if label == fail:
            raise ValueError("boom " + label)
        return f(*a, **k)
    setattr(o, n, g)
for n in ("check", "prune_waits", "sweep", "sweep_remote", "assign"):
    wrap(rt.Router, n, n)
wrap(rt, "untriaged", "untriaged"); wrap(rt, "limits_high", "limits_high")
rc = rt.main([])
print("RAN", ",".join(ran), "RC", rc)
EOF2
zr() { OUT=$(python3 -I "$T/drive.py" "$1" "$S" 2>&1); RC=$?; LOG=$(cat "$T/log"); }
zhb() { python3 -I -c 'import json,sys
print(json.load(open(sys.argv[1]))["errors"])' "$HB"; }
ALL=check,untriaged,prune_waits,sweep,sweep_remote,limits_high,assign
for st in check untriaged prune_waits sweep sweep_remote; do
  reset; cards "$(card 5 Queued 3 "$W")"; zr $st
  chk "Z-$st raises: later steps ran, card still assigned, rc 1, heartbeat names it" '[[ $OUT == *"RAN $ALL RC 1"* && $LOG == *"start claude2 5"* && $(zhb) == *"$st: ValueError"* ]]'
done
reset; cards "$(card 5 Queued 3 "$W")"; zr limits_high
chk "Z-limits raises: fail closed, no start, heartbeat limits + error" '[[ $OUT == *"RC 1"* && $OUT == *"limits check failed"* && $OUT != *"RAN"*assign* && -z $LOG && $(zhb) == *"limits_high"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; zr assign
chk "Z-assign raises: nothing starts, rc 1, heartbeat names it" '[[ $OUT == *"RC 1"* && -z $LOG && $(zhb) == *"assign:"* ]]'
reset; echo 'not json' >"$T/cards.json"; zr none
chk "Z-cards unreadable: sweeps ran, no assign, rc 1" '[[ $OUT == *"RAN prune_waits,sweep,sweep_remote,limits_high RC 1"* && -z $LOG && $(zhb) == *"cards:"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; zr none
chk "Z-ok: every step ran, rc 0, empty errors" '[[ $OUT == *"RAN $ALL RC 0"* && $(zhb) == "[]" ]]'

# Z: #382 P0 all-hands gate (plan: wiki/plans/p0-all-hands.md)
# #1272 (#976 phase 7): buffer of routable cards, target = workers
Q7=(); for n in 11 12 13 14 15 16 17; do Q7+=("$(card "$n" Queued 3 "$W")"); done
bf() { reset; : >"$WL"; rm -f "$T/n" "$SS"; cards "$@"; ROUTE_WORKERS="$W5" ROUTE_STANDING_CMD=$T/bin/standing-n r; }
bf "$(card 5 Now 3 "$W")"
chk "BF1 5 workers, 0 routable: 5 filings, journal line" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 5 ] && grep -q "buffer: routable 0 < target 5, filing 5" "$WL"'
bf "${Q7[@]}"
chk "BF2 7 routable, 5 assigned: 2 left -> 3 filings" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 3 ] && grep -q "buffer: routable 2 < target 5, filing 3" "$WL"'
bf "${Q7[@]}" "$(card 18 Queued 3 "$W")" "$(card 19 Queued 3 "$W")" "$(card 20 Queued 3 "$W")"
chk "BF3 5 routable after assign: no filing" '[[ $LOG != *"standing --apply"* ]] && ! grep -q buffer: "$WL"'
bf "${Q7[@]}" "$(card 30 Queued 3 "$W,\"blocked\"")" "$(tcard 31 Queued 3 "$W" OPEN "Parent")" "$(tcard 32 Queued 3 "$W,\"blocked\"" OPEN "Phase (part of #31)")"
chk "BF4 blocked and parent cards do not count" 'grep -q "buffer: routable 2 < target 5, filing 3" "$WL"'
reset; rm -f "$T/n" "$SS"; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=0 ROUTE_WORKERS="$W5" ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "BF5 filer says nothing due: stop (planner once, 2 asks), no loop" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 2 ] && [ "$(grep -c "^planner " <<<"$LOG")" = 1 ]'
reset; rm -f "$T/n" "$SS"; cards "$(card 5 Now 3 "$W")"; ROUTE_WORKERS="$W5" ROUTE_STANDING_CMD=$T/bin/standing-n r --dry-run
chk "BF6 dry run: no filing" '[[ $LOG != *standing* ]]'
export ROUTE_STANDING_CMD=$T/bin/nofile ROUTE_PLANNER_CMD=$T/bin/nofile  # later parts: no filing
# two workers busy on 5 and 6; no P0 file = today's behaviour
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"
two; two
cards "$(card 5 Now 3 "$W")" "$(card 6 Now 3 "$W")" "$(card 7 Queued 2 "$W")" "$(card 9 Queued 0 "$W")"
two
chk "Z1 no P0 file: nobody stopped, nothing moved" '[[ $LOG != *"stop "* && $LOG != *"move "* ]]'
# P0 = 9 (worker-ok, Queued): both drop their card, one gets 9
: >"$T/log"; p0 9; two
chk "Z2 P0: workers on other cards saved, stopped, freed" '[[ $LOG == *"save claude2 5"* && $LOG == *"stop claude2 5"* && $LOG == *"save claude3 6"* && $LOG == *"stop claude3 6"* ]]'
chk "Z3 stopped cards moved back to Queued" '[[ $LOG == *"act move 5 Queued"* && $LOG == *"act move 6 Queued"* ]]'
chk "Z4 a freed worker gets the P0 card, not its old one" '[[ $LOG == *"start claude2 9"* && $LOG != *"start claude2 5"* && $LOG != *"start claude3 5"* ]]'
chk "Z4b one P0 card for one worker; normal card 7 waits, other idle" '[ "$(grep -c "^start" "$T/log")" = 1 ] && [[ $LOG != *"start claude3 7"* && $OUT == *"claude3: idle, no P0 card"* ]]'
# a worker on the P0 card or a p0-of-N card is never stopped
reset; cards "$(card 9 Queued 0 "$W")" "$(card 8 Queued 0 "$(lab 9)")"; two
cards "$(card 9 Now 0 "$W")" "$(card 8 Now 0 "$(lab 9)")"; : >"$T/log"; p0 9; two
chk "Z5 workers on the P0 card and on a p0-of-9 card keep going" '[[ $LOG != *"stop "* && $LOG != *"move "* ]]'
# a label for another P0 (p0-of-4) does not count
reset; cards "$(card 5 Queued 3 "$(lab 4)")"; r
cards "$(card 5 Now 3 "$(lab 4)")" "$(card 9 Now 0 "$W")"; : >"$T/log"; p0 9; r
chk "Z6 stale p0-of-4 label while P0 is 9: stopped" '[[ $LOG == *"stop claude2 5"* ]]'
# #555: a release file is ignored (warning); the worker is stopped too
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"; two
cards "$(card 5 Now 3 "$W")" "$(card 6 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Queued 0 "$W")"
mkdir -p "$STATE_DIR/P0-release"; : >"$STATE_DIR/P0-release/claude3"; : >"$T/log"; p0 9; two
chk "Z7 release file ignored: both stopped, warning" '[[ $LOG == *"stop claude3 6"* && $LOG == *"stop claude2 5"* && $OUT == *"P0-release/ (claude3) ignored"* ]]'
cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Now 0 "$W")"
: >"$T/log"; two
chk "Z8 release file ignored: no normal card, standby" '[[ $LOG != *"start claude3"* && $OUT == *"claude3: idle, no P0 card to start (P0 #9): p0-standby"* ]]'
rm -rf "$STATE_DIR/P0-release"
# review rows have no process: not touched
reset; cards "$(card 5 Queued 3 "$W")"; r
rm -rf "$T/proc/45"; echo '[{"number":12,"state":"OPEN","url":"u12"}]' >"$T/prs/5"
cards "$(card 5 Now 3 "$W")"; r; : >"$T/log"; p0 9; r
chk "Z9 a card in review is not stopped or moved" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *"move 5"* ]]'
# limits high: the stop pass still runs, nothing starts
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"
echo "$(date +%s),85,10,0" >"$T/limits.csv"; : >"$T/log"; p0 9; r
chk "Z10 limits high: stop pass runs, no start" '[[ $LOG == *"stop claude2 5"* && $LOG != *"start"* && $OUT == *"limits high"* ]]'
# dry-run changes nothing
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 "$W")"; : >"$T/log"; p0 9; r --dry-run
chk "Z11 dry-run: says it, does nothing" '[[ $OUT == *"#5 claude2: p0 -> save"* && -z "$LOG" ]] && [ "$(rows)" = "5:claude2:running" ]'
# save fails: the worker is stopped anyway
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 "$W")"; touch "$T/save-fails"; : >"$T/log"; p0 9; r
chk "Z12 save fails: stopped anyway, card back in Queued" '[[ $OUT == *"NOT SAVED"* || $OUT == *"not saved"* ]] && [[ $LOG == *"stop claude2 5"* && $LOG == *"move 5 Queued"* ]]'
# #1143: every P0 stops workers, whatever its labels (no label gate)
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"; two; two
cards "$(card 5 Now 3 "$W")" "$(card 6 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; : >"$T/log"; p0 9; two
chk "Z30 P0 with no labels: workers saved, stopped, moved back" '[[ $LOG == *"save claude2 5"* && $LOG == *"stop claude2 5"* && $LOG == *"save claude3 6"* && $LOG == *"stop claude3 6"* && $LOG == *"move 5 Queued"* ]]'
# a P0 file that is not JSON: ignored
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; : >"$T/log"; echo "garbage" >"$P0F"; r
chk "Z13 corrupt P0 file: warning, routing as before" '[[ $OUT == *"WARNING"* && $LOG != *"stop "* ]]'
echo '{"card":"x"}' >"$P0F"; r
chk "Z13b P0 without a number: ignored" '[[ $LOG != *"stop "* ]]'
# STOP-ALL wins
reset; cards "$(card 5 Queued 3 "$W")"; p0 9; : >"$STATE_DIR/STOP-ALL"; r
chk "Z14 STOP-ALL set: no P0 pass, no start" '[[ $OUT == *"STOP-ALL set"* && -z "$LOG" ]]'
rm -f "$STATE_DIR/STOP-ALL"
# stale check: flag once per P0
reset; rm -f "$STATE_DIR/P0-stale"; cards "$(card 9 Now 0 "$W")"; p0 9 "$(( $(date +%s) - 600 ))"; r
chk "Z15 fresh P0: no flag" '[ ! -s "$SF" ]'
p0 9 "$(( $(date +%s) - 8000 ))"; r
chk "Z16 P0 without update for 2 h: one flag" '[ "$(grep -c p0-stale "$SF")" = 1 ]'
r
chk "Z17 flagged once, not again" '[ "$(grep -c p0-stale "$SF")" = 1 ]'
upd=$(date -u -d "-10 min" +%Y-%m-%dT%H:%M:%SZ)
rm -f "$STATE_DIR/P0-stale" "$SF"
cards "{\"number\":9,\"status\":\"Now\",\"prio\":0,\"pin\":false,\"state\":\"OPEN\",\"labels\":[$W],\"updated\":\"$upd\"}"; r
chk "Z18 a recent update on the card counts: no flag" '[ ! -s "$SF" ]'
rm -f "$P0F" "$STATE_DIR/P0-stale"
# #467: P0 card without worker-ok = pending: no stops, normal routing
# claude2 busy on 5, claude3 idle
reset; rm -f "$PP" "$SL"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Queued 0 '"P0","manager"')"
: >"$T/log"; p0 9; two
chk "Z19 P0 without worker-ok: nobody stopped or moved" '[[ $LOG != *"stop "* && $LOG != *"move "* ]]'
# #1490: no worker-ok needed: an unlabeled P0 card is startable, so not pending
reset; rm -f "$PP" "$SL"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Queued 0 '"P0"')"; : >"$T/log"; p0 9; two
chk "Z20 P0 card without worker-ok is startable: P0 mode, no waits (#1490)" '[[ $OUT != *"waits"* && ! -e "$PP" ]]'
# only blocked parts (card N manager, p0-of-9 blocked): pending
reset; rm -f "$PP" "$SL"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 '"P0","manager"')" "$(card 8 Queued 0 "$(lab 9),\"blocked\"")"; : >"$T/log"; p0 9; two
chk "Z20a only blocked parts: pending (#1490)" '[[ $OUT == *"waits"* && -f "$PP" ]]'
# a P0 card with the manager label is still held (#860)
reset; rm -f "$PP" "$SL"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Queued 0 '"P0","manager"')"; : >"$T/log"; p0 9; two
chk "Z20b P0 card with manager label: held, others routed" '[[ $LOG != *"start claude3 9"* && $LOG == *"start claude3 7"* ]]'
chk "Z21 pending: one line per tick" '[ "$(grep -c "P0 #9 waits for a startable card" <<<"$OUT")" = 1 ]'
chk "Z22 pending: marker + one secretary item" '[ -f "$PP" ] && [ "$(grep -c "add-local p0 P0 #9 needs a plan + startable cards" "$SL")" = 1 ]'
two
chk "Z23 second pending tick: no 2nd item" '[ "$(wc -l <"$SL")" = 1 ]'
