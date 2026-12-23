#!/bin/bash
# Offline tests for tools/file-standing-card (#953). The board is a
# shellcheck disable=SC2034,SC2016  # RC, LOG are used in eval strings
# fake that logs its arguments. S=path overrides the script.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/file-standing-card"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); }
chk() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
cat >"$T/board" <<'XEOF'
#!/bin/bash
{ printf 'board'; printf ' [%s]' "$@"; echo; } >>"$RT/log"
[ -e "$RT/board-fails" ] && { echo boom >&2; exit 1; }
echo "Queued: #900 $3"
XEOF
chmod +x "$T/board"
cat >"$T/list.md" <<'XEOF'
# list
## aa
- cadence: 7d
- title: Job A
Plan: do A
more A
## bb
- cadence: 2h
- title: Job B
Plan: do B
## broken
- title: no cadence
Plan: x
XEOF
export RT=$T STANDING_LIST=$T/list.md STANDING_STATE=$T/st.json
export ROUTE_BOARD_CMD=$T/board STANDING_NOW=1000000 BACKLOG_LIST=$T/none
export PLANNER_BACKLOG=$T/none  # #999: never the real state dir
r() { OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; LOG=$(cat "$T/log" 2>/dev/null); }
: >"$T/log"
r
chk "F1 dry run names the first item, files nothing" '[[ $OUT == "would file aa"* ]] && [ ! -s "$T/log" ] && [ ! -e "$T/st.json" ]'
r --apply
chk "F2 apply files ONE card: Queued, no worker-ok (#1499), Plan body" '[ "$(grep -c ^board "$T/log")" = 1 ] && [[ $LOG == *"[add] [Queued] [Job A] [Plan: do A more A] [--label] [P4]"* ]]'
chk "F3 never the manager label" '[[ $LOG != *manager* ]]'
STANDING_NOW=1000100 r --apply
chk "F4 next run: A not due (7d), B is filed" '[[ $OUT == "filed bb"* ]] && [ "$(grep -c ^board "$T/log")" = 2 ]'
STANDING_NOW=1000200 r --apply
chk "F5 B within 2h and A within 7d: nothing due, no card" '[[ $OUT == "nothing due" ]] && [ "$(grep -c ^board "$T/log")" = 2 ]'
STANDING_NOW=$((1000100 + 7300)) r --apply
chk "F6 B due again after 2h: filed again, A still not" '[[ $OUT == "filed bb"* ]]'
STANDING_NOW=$((1000000 + 7*86400)) r
chk "F7 A due after exactly 7d" '[[ $OUT == "would file aa"* ]]'
rm -f "$T/st.json"; : >"$T/log"; touch "$T/board-fails"
r --apply
chk "F8 board failure: rc 1, nothing recorded (retried next run)" '[ $RC = 1 ] && [ ! -e "$T/st.json" ]'
rm "$T/board-fails"
STANDING_LIST=$T/none r
chk "F9 list missing: rc 1" '[ $RC = 1 ]'
# #994: dedup on the last-filed card
rm -f "$T/st.json"; : >"$T/log"
STANDING_NOW=2000000 r --apply
chk "F10 filing records the card number" 'grep -q "\"aa@card\": 900" "$T/st.json"'
STANDING_NOW=$((2000000 + 8*86400)) STANDING_OPEN=900,5 r --apply
chk "F11 A due by cadence but card 900 still open: skipped, B filed instead" '[[ $OUT == "filed bb"* ]]'
STANDING_NOW=$((2000000 + 8*86400 + 10)) STANDING_OPEN=900 r --apply
chk "F12 only open-card jobs due: says so, files nothing" '[[ $OUT == "open card of the same job" ]]'
STANDING_NOW=$((2000000 + 8*86400 + 10)) STANDING_OPEN=5 r --apply
chk "F13 card 900 closed: A filed again" '[[ $OUT == "filed aa"* ]]'
# #995: backlog (phase 2 of #976). Standing list empty -> backlog used.
cat >"$T/backlog.md" <<'XEOF'
# backlog
## j1
- title: Job 1
- source: wiki/plans/x.md
Plan: do one
more one
- filed: #50
## j2
- title: Job 2
Plan: do two
## j3
- title: Job 3
Plan: do three
XEOF
printf '# empty\n' >"$T/empty.md"
export BACKLOG_LIST=$T/backlog.md
: >"$T/log"; rm -f "$T/st.json"
STANDING_LIST=$T/empty.md r
chk "B1 dry run: top unfiled entry (j2; j1 has a filed line), nothing changed" '[[ $OUT == "would file j2: Job 2" ]] && [ ! -s "$T/log" ] && [ ! -e "$T/st.json" ]'
cp "$T/backlog.md" "$T/backlog.orig"
STANDING_LIST=$T/empty.md r --apply
chk "B2 apply files j2 as P4 Queued card, no worker-ok (#1499)" '[ "$(grep -c ^board "$T/log")" = 1 ] && [[ $LOG == *"[add] [Queued] [Job 2] [Plan: do two] [--label] [P4]"* ]]'
chk "B3 backlog.md byte-identical; state has backlog:j2 only" 'cmp -s "$T/backlog.md" "$T/backlog.orig" && grep -q "\"backlog:j2\"" "$T/st.json" && ! grep -q "backlog:j3" "$T/st.json"'
STANDING_LIST=$T/empty.md r --apply
chk "B4 next run files j3, not j2 again; j1 (hand-written filed line) never" '[[ $OUT == "filed j3"* ]] && [[ $LOG == *"[Job 3]"* ]] && [[ $LOG != *"[Job 1]"* ]] && cmp -s "$T/backlog.md" "$T/backlog.orig"'
STANDING_LIST=$T/empty.md r --apply
chk "B5 all filed: nothing due, no card" '[[ $OUT == "nothing due" ]] && [ "$(grep -c ^board "$T/log")" = 2 ]'
rm -f "$T/st.json"; : >"$T/log"
r --apply
chk "B7 a due standing job goes before the backlog, and is P4" '[[ $OUT == "filed aa"* ]] && [[ $LOG == *"[--label] [P4]"* ]] && [[ $LOG != *worker-ok* ]] && ! grep -q "Job 1" "$T/log"'
cp "$T/backlog.md" "$T/b2.md"; echo "- filed: #7" >>"$T/b2.md"
BACKLOG_LIST=$T/none STANDING_LIST=$T/empty.md r
chk "B8 backlog file missing: nothing due, rc 0" '[[ $OUT == "nothing due" ]] && [ $RC = 0 ]'
rm -f "$T/st.json"; touch "$T/board-fails"; printf '## j9\n- title: T9\nPlan: p9\n' >"$T/b9.md"; cp "$T/b9.md" "$T/b9.orig"
BACKLOG_LIST=$T/b9.md STANDING_LIST=$T/empty.md r --apply
chk "B9 board failure: rc 1, nothing recorded" '[ $RC = 1 ] && cmp -s "$T/b9.md" "$T/b9.orig" && [ ! -e "$T/st.json" ]'
rm "$T/board-fails"
# #999: the planner's backlog (state dir) is read after backlog.md.
rm -f "$T/st.json"; printf '## pl1\n- title: Planner 1\nPlan: pp\n' >"$T/pb.md"
PLANNER_BACKLOG=$T/pb.md BACKLOG_LIST=$T/b9.md STANDING_LIST=$T/empty.md r --apply
chk "B10 backlog.md entry goes before a planner entry" '[[ $OUT == "filed j9"* ]]'
PLANNER_BACKLOG=$T/pb.md BACKLOG_LIST=$T/b9.md STANDING_LIST=$T/empty.md r --apply
chk "B11 then the planner entry is filed and recorded" '[[ $OUT == "filed pl1"* ]] && grep -q "\"backlog:pl1\"" "$T/st.json"'
# #1641: board exit 3 = twin of open card #N: record it, file the next
cat >"$T/board3" <<'XEOF'
#!/bin/bash
{ printf 'board'; printf ' [%s]' "$@"; echo; } >>"$RT/log"
[[ $3 == "Job 2" ]] && { echo "board: #55 looks like a twin: x" >&2; exit 3; }
echo "Queued: #901 $3"
XEOF
chmod +x "$T/board3"; rm -f "$T/st.json"; : >"$T/log"
export ROUTE_BOARD_CMD=$T/board3
STANDING_LIST=$T/empty.md r --apply
chk "B12 exit 3 (twin): rc 0, recorded as filed #55 (twin)" '[ $RC = 0 ] && [[ $OUT == *"#55 (twin)"* ]] && grep -q "\"backlog:j2\"" "$T/st.json"'
STANDING_LIST=$T/empty.md r --apply
chk "B13 next run files j3, not j2 again" '[[ $OUT == "filed j3"* ]] && [ "$(grep -c "Job 2" "$T/log")" = 1 ]'
export ROUTE_BOARD_CMD=$T/board
export BACKLOG_LIST=$T/none
# #2419: 12-22 twins: same title filed twice (planner entry back under
# a new id; a body with no file path passes the board twin check)
cat >"$T/pl1.md" <<'XEOF'
## p1
- title: Same job
Plan: do it
XEOF
sed 's/^## p1/## p1b/' "$T/pl1.md" >"$T/pl2.md"
rm -f "$T/st.json"; : >"$T/log"
STANDING_LIST=$T/empty.md PLANNER_BACKLOG=$T/pl1.md r --apply
STANDING_LIST=$T/empty.md PLANNER_BACKLOG=$T/pl2.md STANDING_NOW=1000075 r --apply
chk "D1 second run, same title, new id: one card" '[ "$(grep -c "Same job" "$T/log")" = 1 ]'
STANDING_LIST=$T/empty.md PLANNER_BACKLOG=$T/pl2.md STANDING_NOW=1009000 STANDING_OPEN=900 r --apply
chk "D2 an hour later, card 900 still open: still one card" '[ "$(grep -c "Same job" "$T/log")" = 1 ]'
STANDING_LIST=$T/empty.md PLANNER_BACKLOG=$T/pl2.md STANDING_NOW=1009000 r --apply
chk "D3 card closed: the title may be filed again" '[ "$(grep -c "Same job" "$T/log")" = 2 ]'
# lock: two runs at once, slow board -> one card
cat >"$T/slow" <<'XEOF'
#!/bin/bash
sleep 1; exec "$RT/board" "$@"
XEOF
chmod +x "$T/slow"; rm -f "$T/st.json"; : >"$T/log"
for i in 1 2; do ROUTE_BOARD_CMD=$T/slow STANDING_LIST=$T/empty.md PLANNER_BACKLOG=$T/pl1.md python3 -I "$S" --apply >/dev/null 2>&1 & done; wait
chk "D4 two runs at once: one card per title" '[ "$(grep -c "Same job" "$T/log")" = 1 ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
