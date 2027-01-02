# shellcheck shell=bash
# Part 3 of test_board.sh, sourced by it (#1048): the whole file made
# the linter use 300+ MB. Same shell and variables; it sees
# each part alone, so SC2154 (unassigned variable) is off.
# shellcheck disable=SC2016,SC2034,SC2154
# #417: board ensure TITLE -> number of the open card with that
# title; none -> a new by-claude card in Queued, number only.
before=$(python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))["issues"]))' "$STATE")
n1=$($B ensure "Deep GitHub  review" 2>&1); rc=$?
check "E1 ensure new: prints only the new number" '[ $rc -eq 0 ] && [ "$n1" = $((before + 1)) ] && [ "$(title "$n1")" = "Deep GitHub review" ] && [ "$(raw "$n1")" = Queued ]'
check "E2 ensure new: by-claude, tagged, body says why" 'calls | grep "^issue create" | tail -1 | grep -q -- "--label by-claude --label manager --body \[L4\] Task line with no issue (#417)."'
check "E2b ensure new as manager: --label manager (#901)" 'calls | grep "^issue create" | tail -1 | grep -q -- "--label by-claude --label manager --body"'
n2=$($B ensure "Deep GitHub review" 2>&1)
nissues() { python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))["issues"]))' "$STATE"; }
check "E3 ensure again: same card, no new issue" '[ "$n2" = "$n1" ] && [ "$(nissues)" = "$n1" ]'
$B move "$n1" Done --user-asked >/dev/null 2>&1
n3=$($B ensure "Deep GitHub review" 2>&1)
check "E4 closed card: ensure opens a new one" '[ "$n3" = $((n1 + 1)) ]'
out=$($B ensure "" 2>&1); rc=$?
check "E5 ensure empty title: usage, exit 2" '[ $rc -eq 2 ]'
# #901: a worker's ensure makes no manager label; a reuse relabels nothing
nw=$(CLAUDE_AGENT=claude3 $B ensure "Worker line 901" 2>&1)
check "E2c ensure new as claude3: no manager label (#901)" 'calls | grep "^issue create" | tail -1 | grep -q -- "--label by-claude --body" && ! calls | grep "^issue create" | tail -1 | grep -q manager'
nc=$(calls | wc -l); $B ensure "Worker line 901" >/dev/null 2>&1
check "E2d ensure reuse: no create, no edit (#901)" '! calls | tail -n +$((nc+1)) | grep -qE "^issue (create|edit)"'
# #598: ensure never reuses a card in Verify/Parked/Waiting on user
nv=$($B ensure "Verify twin line" 2>&1)
$B move "$nv" Verify >/dev/null 2>&1 || $B verify "$nv" --no-test t >/dev/null 2>&1
nv2=$($B ensure "Verify twin line" 2>&1)
check "E6 ensure: only match in Verify -> new Queued card (#598)" '[ "$(raw "$nv")" = Verify ] && [ "$nv2" = $((nv + 1)) ] && [ "$(raw "$nv2")" = Queued ]'
nv3=$($B ensure "Verify twin line" 2>&1)
check "E7 ensure: the Queued match is reused (#598)" '[ "$nv3" = "$nv2" ]'
$B move "$nv2" "Pending approval" >/dev/null 2>&1
nv4=$($B ensure "Verify twin line" 2>&1)
check "E8 ensure: Pending approval match skipped too (#598)" '[ "$(raw "$nv2")" = "Pending approval" ] && [ "$nv4" != "$nv" ] && [ "$nv4" != "$nv2" ]'
# lint: a task line naming a card that is not in Now (old "updated")
out=$(LINT_DAYS=100000 BOARD_NOW="echo $nv claude" $B lint 2>&1)
check "E9 lint: task line names a Verify card -> warned (#598)" '[[ "$out" == *"#$nv named by a task line but in [Verify], not Now"* ]]'
out=$(LINT_DAYS=100000 BOARD_NOW="echo $nv4 claude" $B focus "$nv4" >/dev/null 2>&1; LINT_DAYS=100000 BOARD_NOW="echo $nv4 claude" $B lint 2>&1)
check "E10 lint: a line naming a Now card is not warned (#598)" '[[ "$out" != *"named by a task line"* ]]'
# #568: a twin card board ensure made from a reworded task line
# (stub body, by-claude, only Claude's comments) may close; a card
# the user commented on, or with a real body, still may not.
ns=$($B ensure "Twin of a reworded line" 2>&1)
icomment "$ns" "[claude] Status: working."
out=$($B move "$ns" Done 2>&1); rc=$?
check "S1 #568 unused ensure stub: Done closes it" '[ $rc -eq 0 ] && [ "$out" = "#$ns -> Done" ] && [ "$(state "$ns")" = CLOSED ]'
ns=$($B ensure "Twin the user answered" 2>&1)
icomment "$ns" "Keep this one please"
out=$($B move "$ns" Done 2>&1); rc=$?
check "S2 #568 stub with a user comment: refused, open" '[ $rc -ne 0 ] && [ "$(state "$ns")" = OPEN ] && [[ "$out" == *"is open: use"* ]]'
nr=$($B add Queued "Real card" "Build the thing" 2>&1); nr=${nr#*#}; nr=${nr%% *}
out=$($B move "$nr" Done 2>&1); rc=$?
check "S3 #568 by-claude card with a real body: refused" '[ $rc -ne 0 ] && [ "$(state "$nr")" = OPEN ]'
ns=$($B ensure "Stub the user took over" 2>&1)
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s["issues"][sys.argv[2]]["labels"]=[]; json.dump(s,open(sys.argv[1],"w"))' "$STATE" "$ns"
out=$($B move "$ns" Done 2>&1); rc=$?
check "S4 #568 stub body without by-claude: refused" '[ $rc -ne 0 ] && [ "$(state "$ns")" = OPEN ]'
# #455: Pending approval (plan 450): no open question needed, lint
# never flags it (not "asks nothing", not stale), news does not move it.
np=$($B ensure "Install TOTP helper" 2>&1)
icomment "$np" "[claude] Needs: gsu (no question here)"
out=$($B move "$np" "Pending approval" 2>&1); rc=$?
check "PA1 move to Pending approval without a question: accepted" '[ $rc -eq 0 ] && [ "$(head -n 1 <<<"$out")" = "#$np -> Pending approval" ] && $B list "Pending approval" | grep -q "^#$np \[Pending approval\]"'
# #683: the move says what stages the plan. A throwaway repo with an
# origin: steps file on origin/main, only in the work tree, or none.
QR=$T/qrepo; git init -q --bare "$T/qorigin.git"; git init -q -b main "$QR"
qg() { git -C "$QR" -c user.name=t -c user.email=t@x "$@"; }
mkdir -p "$QR/wiki/queue"; printf '# x\n/bin/true\n' > "$QR/wiki/queue/$np.steps"
qg remote add origin "$T/qorigin.git"; qg add -A; qg commit -qm s; qg push -q origin HEAD:main; qg fetch -q
$B move "$np" Queued >/dev/null
out=$(BOARD_QUEUE_REPO=$QR $B move "$np" "Pending approval" 2>&1); rc=$?
check "PA1q #683 steps on main: 'queue-ask will stage it'" '[ $rc -eq 0 ] && [[ "$out" == *"#$np: wiki/queue/$np.steps is on main: queue-ask will stage it"* ]]'
qg rm -q "wiki/queue/$np.steps"; qg commit -qm r; qg push -q origin HEAD:main; qg fetch -q
mkdir -p "$QR/wiki/queue"; printf '# x\n/bin/true\n' > "$QR/wiki/queue/$np.steps"
$B move "$np" Queued >/dev/null
out=$(BOARD_QUEUE_REPO=$QR $B move "$np" "Pending approval" 2>&1)
check "PA1r #683 steps only in the work tree: 'not on origin/main yet'" '[[ "$out" == *"is not on origin/main yet: merge its PR"* ]] && [[ "$out" != *"is on main"* ]]'
rm "$QR/wiki/queue/$np.steps"; $B move "$np" Queued >/dev/null
out=$(BOARD_QUEUE_REPO=$QR $B move "$np" "Pending approval" 2>&1)
check "PA1n #683 no steps file: 'not a gsu card'" '[[ "$out" == *"no wiki/queue/$np.steps: not a gsu card"* ]]'
check "PA1s #460 move to Pending approval: snapshot line shows it" 'grep -qx "#$np \[Pending approval\] .*" "$T/snap"'
out=$(LINT_DAYS=0 $B lint 2>&1)
check "PA2 lint: Pending approval card neither 'asks nothing' nor stale" '[[ "$out" != *"#$np "* ]]'
comment "$np" "When does this run?"
out=$($B news 2>&1)
check "PA3 news: user comment on a Pending card leaves it there" '[[ "$out" == *"#$np comment: When does this run?"* && "$out" != *"#$np comment:"*"moved"* ]] && $B list "Pending approval" | grep -q "^#$np "'
out=$($B list Now "Pending approval" 2>&1); rc=$?
check "PA4 list Now + Pending approval: card listed once" '[ $rc -eq 0 ] && [ "$(echo "$out" | grep -c "^#$np ")" = 1 ]'
out=$(FAKE_OLD_OPTS=1 $B list Verify "Pending approval" 2>/dev/null); rc=$?
err=$(FAKE_OLD_OPTS=1 $B list Verify "Pending approval" 2>&1 >/dev/null)
check "PA5 board without the option: list skips it, warns, exit 0" '[ $rc -eq 0 ] && [[ "$err" == *"no status '"'"'Pending approval'"'"' on this board, skipped"* ]] && [[ "$out" != *"Pending approval"* ]]'
out=$($B list Nope Nada 2>&1); rc=$?
check "PA6 list: only unknown names -> the usual error, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"unknown status '"'"'Nope'"'"'"* ]]'
# #491: qa-note = say, then mark; a refused say marks nothing.
printf '92\t%s\tnote card\n' $((now + 47*3600)) >> "$BOARD_QA"; printf 'status\n' > "$T/note.txt"
out=$($B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN1 qa-note: say called with the file, card marked noted" '[ $rc -eq 0 ] && grep -q "^say OWNER/REPO#92 -F $T/note.txt" "$T/say.args" && grep -q "^92	" "$BOARD_QA.notes"'
$B qa-noted 92 >/dev/null; sed -i '/^92\t/d' "$BOARD_QA.notes"
out=$(FAKE_SAY_FAIL=1 $B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN2 qa-note: say fails -> rc != 0, not marked (#491)" '[ $rc -ne 0 ] && [[ "$out" == *"refused"* ]] && ! grep -q "^92	" "$BOARD_QA.notes"'
out=$(FAKE_SAY_FAIL=1 FAKE_SAY_ERR="refused: would hide the open question on #92 (its buttons); x" $B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN4 qa-note: open ask refusal -> marked noted, rc 0 (#666)" '[ $rc -eq 0 ] && [[ "$out" == "#92: open ask still shown; marked noted" ]] && grep -q "^92	" "$BOARD_QA.notes"'
sed -i '/^92\t/d' "$BOARD_QA.notes"
out=$(FAKE_SAY_FAIL=1 FAKE_SAY_ERR="refused: something else" $B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN5 qa-note: other refusal -> rc 1+, not marked (#666)" '[ $rc -ne 0 ] && ! grep -q "^92	" "$BOARD_QA.notes"'
out=$($B qa-note 999 -F "$T/note.txt" 2>&1); rc=$?
check "QN3 qa-note on a card not in watch: error, nothing said" '[ $rc -ne 0 ] && [[ "$out" == *"not in QA watch"* ]]'
# #688: qa-note keeps an open ask marker (the secretary refuses to hide it)
printf 'status\n' > "$T/note.txt"; cp "$T/note.txt" "$T/note.keep"
out=$($B qa-note 92 -F "$T/note.txt" 2>&1)
check "QN4 no open ask: text unchanged" '[ "$(cat "$T/say.body")" = status ]'
$B qa-noted 92 >/dev/null; sed -i '/^92\t/d' "$BOARD_QA.notes"
icomment 92 "[claude] Which? <!-- ask: a|b -->"
out=$($B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN5 open ask: Still-open line (#5098) + marker appended, post works" '[ $rc -eq 0 ] && [ "$(cat "$T/say.body")" = "$(printf "status\nStill open: [claude] Which?\n<!-- ask: a|b -->")" ] && grep -q "^92	" "$BOARD_QA.notes"'
check "QN6 the user file is not changed" 'cmp -s "$T/note.txt" "$T/note.keep"'
$B qa-noted 92 >/dev/null; sed -i '/^92\t/d' "$BOARD_QA.notes"
printf 'status\n<!-- ask: a|b -->\n' > "$T/note2.txt"
out=$($B qa-note 92 -F "$T/note2.txt" 2>&1)
check "QN7 file has a marker: not doubled" '[ "$(grep -c "<!-- ask:" "$T/say.body")" = 1 ]'
# #1046: never read the live routes.db; the tests below name their own
export ROUTE_DB=$T/no-routes.db
# #613: is-open (tools/doing gate) with its own fake gh
printf '#!/bin/sh\ncase "$3" in 5) echo OPEN;; 6) echo CLOSED;;\n 7) echo "Could not resolve to an issue" >&2; exit 1;;\n *) echo "HTTP 502" >&2; exit 1;; esac\n' > "$T/gh613"; chmod +x "$T/gh613"
r=""; for n in 5 6 7 8; do GH=$T/gh613 $B is-open $n 2>/dev/null; r="$r$?"; done; out=$r
check "IO1 is-open: open 0, closed 1, missing 1, gh error 3 (#613)" '[ "$r" = 0113 ]'
# #818: --manager: 4 for a worker's card (live label or snapshot Agent)
printf '#!/bin/sh\ncase "$3" in 9) echo "OPEN P1 worker-ok";; 8) echo "HTTP 502" >&2; exit 1;; 11|13|14) echo "OPEN blocked";; *) echo "OPEN P1";; esac\n' > "$T/gh818"; chmod +x "$T/gh818"
printf '#10 [Queued] w {claude2}\n#11 [Now] m {claude} {blocked}\n#12 [Queued] worker-ok in title {claude}\n#14 [Queued] b {claude3} {blocked}\n' > "$T/snap818"
r=""; for a in "9" "9 --manager" "10 --manager" "11 --manager" "12 --manager" "8 --manager" "5 --bogus"; do
  read -ra args <<< "$a"
  BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open "${args[@]}" >/dev/null 2>&1; r="$r$?"; done; out=$r
check "IO2 #818/#1499 is-open --manager: worker-ok label IGNORED (0), Agent claudeN 4, Queued {claude} no manager label 4, else 0; gh error 3" '[ "${r:0:6}" = 004043 ] && [ "${r:6}" != 0 ] && [ "${r:6}" != 4 ]'
# #818 addendum (#703): blocked (live label) and Agent not {claude} -> 4
o13=$(BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 13 --manager 2>/dev/null); r13=$?
o14=$(BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 14 --manager 2>/dev/null); r14=$?
o9=$(BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 9 --manager 2>/dev/null)
o11=$(BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 11 --manager 2>/dev/null)
BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 13 >/dev/null 2>&1; r13p=$?
out="13:$r13/$o13 14:$r14/$o14 9:$o9 11:$o11 13p:$r13p"
check "IO3 #818 blocked, no Agent: 4 blocked; {claude}: 0; claudeN: worker-ok; worker-ok label alone: ignored; no --manager: 0" '[ "$out" = "13:4/blocked 14:4/worker-ok 9: 11: 13p:0" ]'
# #838 (opt-out, #830): manager label or {claude} -> 0; Queued, no label -> 4
printf '#!/bin/sh\ncase "$3" in 21|24) echo "OPEN manager";; 25) echo "OPEN manager blocked";; *) echo "OPEN P2";; esac\n' > "$T/gh838"; chmod +x "$T/gh838"
printf '#20 [Queued] w\n#21 [Queued] m\n#22 [Now] mine\n#23 [Queued] c {claude}\n#24 [Queued] both {claude3}\n#25 [Queued] mb\n' > "$T/snap838"
r=""; for n in 20 21 22 23 24 25 26; do BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open $n --manager >/dev/null 2>&1; r="$r$?"; done
o20=$(BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 20 --manager 2>/dev/null)
BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 20 >/dev/null 2>&1; r20p=$?
out="$r $o20 $r20p"
check "IO4 #838 --manager: Queued no label 4, manager label 0, Now 0, {claude} no label 4, label beats claudeN, blocked+label 0, unlisted 0" '[ "$out" = "4004000 worker-ok 0" ]'
# #1499: the live worker-ok label is no longer read (was #1292: it beat the {claude} tag)
printf '#!/bin/sh\ncase "$3" in 30) echo "OPEN worker-ok";; 31) echo "OPEN worker-ok manager";; *) echo "OPEN P2";; esac\n' > "$T/gh1292"; chmod +x "$T/gh1292"
printf '#30 [Queued] h {claude}\n#31 [Now] m {claude}\n#32 [Now] own {claude}\n' > "$T/snap1292"
r=""; for n in 30 31 32; do BOARD_SNAPSHOT=$T/snap1292 GH=$T/gh1292 $B is-open $n --manager >/dev/null 2>&1; r="$r$?"; done
o30=$(BOARD_SNAPSHOT=$T/snap1292 GH=$T/gh1292 $B is-open 30 --manager 2>/dev/null)
check "IO6 #1499 --manager: Queued {claude} no manager label 4 worker-ok (handoff); manager label 0; Now 0" '[ "$r $o30" = "400 worker-ok" ]'
# #1046: a routes.db row (any state) refuses the manager's gate, even with label manager
python3 -I -c "
import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
c.execute('CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT)')
c.execute(\"INSERT INTO routes VALUES(21,'claude4',0,0,'review',NULL)\")
c.commit()" "$T/routes1046.db"
o21=$(ROUTE_DB=$T/routes1046.db BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 21 --manager 2>/dev/null); r21=$?
ROUTE_DB=$T/routes1046.db BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 21 >/dev/null 2>&1; r21p=$?
BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 21 --manager >/dev/null 2>&1; r21n=$?
ROUTE_DB=$T/routes1046.db BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 22 --manager >/dev/null 2>&1; r22=$?
out="$r21/$o21 $r21p $r21n $r22"
check "IO5 #1046 --manager with a route row: 4 routed to claude4; no --manager 0; no db 0; other card 0" '[ "$out" = "4/routed to claude4 0 0 0" ]'
# #596: add -F FILE reads the body; a lone path is refused
printf 'Body from a file\nline two\n' > "$T/body596.txt"
out=$($B add Queued "T596 file" -F "$T/body596.txt" 2>&1); rc=$?
check "AF1 add -F: body is the file content (#596)" '[ $rc -eq 0 ] && python3 -c "import json,sys; b=[i[\"body\"] for i in json.load(open(sys.argv[1]))[\"issues\"].values() if i[\"title\"]==\"T596 file\"][0]; sys.exit(0 if \"Body from a file\" in b and \"/body596\" not in b else 1)" "$STATE"'
out=$($B add Queued "T596 path" "/tmp/x/card-nit.md" 2>&1); rc=$?
check "AF2 add: lone path BODY refused, no card (#596)" '[ $rc -ne 0 ] && [[ "$out" == *"use -F FILE"* ]] && ! grep -q "T596 path" "$STATE"'
# literal ~ on purpose: the board must refuse it unexpanded
# shellcheck disable=SC2088
out=$($B add Queued "T596 home" "~/notes.md" 2>&1); rc=$?
check "AF3 add: ~ path BODY refused (#596)" '[ $rc -ne 0 ] && [[ "$out" == *"use -F FILE"* ]]'
out=$($B add Queued "T596 sentence" "See /etc/hosts for the fix" 2>&1); rc=$?
check "AF4 add: sentence containing a path accepted (#596)" '[ $rc -eq 0 ] && grep -q "T596 sentence" "$STATE"'
out=$($B add Queued "T596 both" "text" -F "$T/body596.txt" 2>&1); rc=$?
check "AF5 add: BODY and -F together = usage error (#596)" '[ $rc -ne 0 ] && ! grep -q "T596 both" "$STATE"'
out=$($B add Queued "T596 missing" -F "$T/nope.txt" 2>&1); rc=$?
check "AF6 add -F missing file: error, no card (#596)" '[ $rc -ne 0 ] && [[ "$out" == *"cannot read"* ]] && ! grep -q "T596 missing" "$STATE"'
# #655: adding "(part of #P)" takes worker-ok off #P and posts one note there
out=$($B add Queued "T655 parent" --label worker-ok 2>&1); par=$(printf '%s' "$out" | grep -o '#[0-9]*' | head -1 | tr -d '#')
out=$($B add Queued "T655 other" --label worker-ok 2>&1); oth=$(printf '%s' "$out" | grep -o '#[0-9]*' | head -1 | tr -d '#')
rm -f "$T/say.args"
out=$($B add Queued "T655 phase A (part of #$par)" --label worker-ok 2>&1); rc=$?
check "PO1 add (part of #P): worker-ok off #P, one note on #P (#655)" '[ $rc -eq 0 ] && [[ "$(labels $par)" != *worker-ok* ]] && grep -q "^say OWNER/REPO#$par -F " "$T/say.args" && grep -q "worker-ok removed" "$T/say.body"'
check "PO2 the new sub-card keeps its own worker-ok; an unrelated card too" '[[ "$(labels $((oth+1)))" == *worker-ok* ]] && [[ "$(labels $oth)" == *worker-ok* ]]'
rm -f "$T/say.args"
out=$($B add Queued "T655 phase B (part of #$par)" 2>&1); rc=$?
check "PO3 second sub-card: no second note (worker-ok already gone) (#655)" '[ $rc -eq 0 ] && [ ! -e "$T/say.args" ]'
out=$($B add Queued "T655 no marker" --label worker-ok 2>&1)
check "PO4 a title without the marker touches nobody" '[[ "$(labels $oth)" == *worker-ok* ]]'
out=$(FAKE_SAY_FAIL=1 $B add Queued "T655 phase C (part of #$oth)" 2>&1); rc=$?
check "PO5 note refused: card still made (exit 0), warns (#655)" '[ $rc -eq 0 ] && [[ "$out" == *"do it by hand"* ]] && grep -q "T655 phase C" "$STATE"'
# #678: qa-backfill gives unwatched Verify cards a watch row
nof() { printf '%s' "$1" | grep -o '#[0-9]*' | head -1 | tr -d '#'; }
w=$(nof "$($B add Queued "T678 watched" 2>&1)"); $B move "$w" Verify >/dev/null 2>&1
s=$(nof "$($B add Verify "T678 has steps" 2>&1)")
icomment "$s" "[L4] How to test #$s:
1. Open it."
x=$(nof "$($B add Verify "T678 no steps" 2>&1)")
icomment "$x" "[claude] shipped in PR 9"
row_w=$(grep "^$w	" "$BOARD_QA"); cp "$BOARD_QA" "$T/qa.678"
rm -f "$T/say.args"
out=$($B qa-backfill --dry-run 2>&1); rc=$?
check "QB1 dry-run: lists both, writes nothing, posts nothing (#678)" '[ $rc -eq 0 ] && [[ "$out" == *"#$s would get a QA watch"*"has test steps"* && "$out" == *"#$x would get a QA watch"*"would post test steps"* && "$out" != *"#$w "* ]] && cmp -s "$BOARD_QA" "$T/qa.678" && [ ! -e "$T/say.args" ]'
# appending fake secretary: every post is one line (the shared one overwrites)
printf '#!/bin/sh\necho "$*" >> "%s/say678.log"\ncat "$4" > "%s/say.body"\n' "$T" "$T" > "$T/sec678"; chmod +x "$T/sec678"
out=$(SECRETARY=$T/sec678 $B qa-backfill 2>&1); rc=$?
check "QB2 card with a watch: row untouched (#678)" '[ $rc -eq 0 ] && [ "$(grep "^$w	" "$BOARD_QA")" = "$row_w" ] && [[ "$out" != *"#$w "* ]]'
check "QB3 cards without a watch get one row, due in 48 h (#678)" '[ "$(grep -c "^$s	" "$BOARD_QA")" = 1 ] && [ "$(grep -c "^$x	" "$BOARD_QA")" = 1 ] && [ $(( $(awk -F"\t" -v n=$x "\$1==n{print \$2}" "$BOARD_QA") - $(date +%s) )) -gt 172000 ]'
check "QB4 steps posted only where none existed, with ok|problem (#678)" '[ "$(grep -c "" "$T/say678.log")" = 1 ] && grep -q "^say OWNER/REPO#$x -F " "$T/say678.log" && grep -q "^How to test #$x:" "$T/say.body" && grep -q "<!-- ask: ok|problem -->" "$T/say.body"'
rm -f "$T/say.args"; out=$($B qa-backfill 2>&1)
check "QB5 second run: nothing to do, nothing posted (#678)" '[[ "$out" == "qa-backfill: 0 card(s)" ]] && [ ! -e "$T/say.args" ]'
y=$(nof "$($B add Verify "T678 refused" 2>&1)")
out=$(FAKE_SAY_FAIL=1 $B qa-backfill 2>&1); rc=$?
check "QB6 post refused: exit 2, no row written (#678)" '[ $rc -eq 2 ] && ! grep -q "^$y	" "$BOARD_QA"'
out=$($B move "$w" Queued 2>&1; $B move "$w" Verify 2>&1)
check "QB7 move N Verify warns: use board verify (#678)" '[[ "$out" == *"warning: use '\''board verify $w --test FILE'\''"* ]]'
out=$($B move "$w" Queued 2>&1)
check "QB8 move to another column: no warning" '[[ "$out" != *warning* ]]'
# #786: log issues (REFLECTION_ISSUE, SIGNALS_ISSUE) are not cards
lg=$(nof "$($B add Verify "T786 log issue" 2>&1)")
lg2=$(nof "$($B add Verify "T786 signals log" 2>&1)")
ok=$(nof "$($B add Verify "T786 real card" 2>&1)")
printf 'REFLECTION_REPO=OWNER/REPO\nREFLECTION_ISSUE=OWNER/REPO#%s\nSIGNALS_ISSUE=OWNER/REPO#%s\n' "$lg" "$lg2" > "$T/refl.env"
out=$(REFLECT_ENV=$T/refl.env $B qa-backfill --dry-run 2>&1)
check "LG1 backfill skips both log issues, keeps real card (#786)" '[[ "$out" != *"#$lg "* && "$out" != *"#$lg2 "* && "$out" == *"#$ok would"* ]]'
# #1002: lint skips log issues; sibling-step titles are not duplicates
out=$(REFLECT_ENV=$T/refl.env LINT_DAYS=100000 $B lint 2>&1)
check "LI1 lint: log issue in Verify not flagged, real unwatched card is (#1002)" '[[ "$out" != *"#$lg in [Verify]"* && "$out" != *"#$lg2 in [Verify]"* && "$out" == *"#$ok in [Verify] with no QA watch"* ]]'
$B add Queued "X1002 (step 2, part of #237)" >/dev/null; $B add Queued "Y1002 (step 4, part of #237)" >/dev/null
$B add Queued "Zq1002 1/2: tt" >/dev/null; $B add Queued "Zq1002 2/2: tt" >/dev/null
$B add Queued "UX check failed: aa1002 (live app)" >/dev/null; $B add Queued "UX check failed: bb1002 (live app)" >/dev/null
$B add Queued "P1 health: status-now failing 1002" >/dev/null; $B add Queued "P1 health: status-now failing 1002" >/dev/null
out=$(LINT_DAYS=100000 $B lint 2>&1)
check "LI2 lint: same 'part of #N' steps are no pair (#1002)" '[[ "$out" != *"X1002"* ]]'
check "LI3 lint: differing N/M counters are no pair (#1002)" '[[ "$out" != *"Zq1002"* ]]'
check "LI4 lint: UX check pairs are no pair (#1002)" '[[ "$out" != *"aa1002"* ]]'
check "LI5 lint: identical titles are still a pair (#1002)" '[[ "$out" == *"may be duplicates"*"failing 1002"*"failing 1002"* ]]'
# #1231: titles differing only in PR/card numbers are not duplicates
$B add Queued "Review follow-up: PR 905 (part of #844)" >/dev/null; $B add Queued "Review follow-up: PR 910 (part of #1149)" >/dev/null
$B add Queued "Rework follow-up: PR 777 done" >/dev/null; $B add Queued "Rework follow-up: PR 777 done!" >/dev/null
$B add Queued "Tidy the wiki index pages qz" >/dev/null; $B add Queued "Tidy the wiki index pages qz." >/dev/null
out=$(LINT_DAYS=100000 $B lint 2>&1)
check "LI6 lint: differing PR/card numbers are no pair (#1231)" '[[ "$out" != *"PR 905"* ]]'
check "LI7 lint: same PR number is still a pair (#1231)" '[[ "$out" == *"may be duplicates"*"PR 777"* ]]'
check "LI8 lint: plain near-identical titles are still a pair (#1231)" '[[ "$out" == *"may be duplicates"*"Tidy the wiki index pages qz"* ]]'
# #1354: phase and batch siblings are not duplicates
$B add Queued "Walker role agent zk1354 (phase 4)" >/dev/null; $B add Queued "Walker role agent zk1354 (phase 5)" >/dev/null
$B add Queued "Desk zm1354 phase 1" >/dev/null; $B add Queued "Desk zm1354 phase 1a" >/dev/null
$B add Queued "Plans zn1354 (batch 1 of 4)" >/dev/null; $B add Queued "Plans zn1354 (batch 2 of 4)" >/dev/null
$B add Queued "Same zp1354 phase 2" >/dev/null; $B add Queued "Same zp1354 phase 2" >/dev/null
out=$(LINT_DAYS=100000 $B lint 2>&1)
check "LI9 lint: phase 4 vs 5 are no pair (#1354)" '[[ "$out" != *"zk1354"* ]]'
check "LI10 lint: phase 1 vs 1a are no pair (#1354)" '[[ "$out" != *"zm1354"* ]]'
check "LI11 lint: batch 1 vs 2 of 4 are no pair (#1354)" '[[ "$out" != *"zn1354"* ]]'
check "LI12 lint: identical phase titles still a pair (#1354)" '[[ "$out" == *"may be duplicates"*"zp1354"* ]]'
out=$(REFLECT_ENV=$T/refl.env $B qa-backfill 2>&1)
check "LG2 backfill: no QA row for log issues (#786)" '! grep -q "^$lg	" "$BOARD_QA" && ! grep -q "^$lg2	" "$BOARD_QA" && grep -q "^$ok	" "$BOARD_QA"'
printf '%s\t%s\tbackfill\n' "$lg" $(( $(date +%s) - 60 )) >> "$BOARD_QA"
out=$(REFLECT_ENV=$T/refl.env $B qa-close 2>&1)
check "LG3 qa-close: log issue stays open, row dropped (#786)" '[ "$(state $lg)" = OPEN ] && ! grep -q "^$lg	" "$BOARD_QA" && [[ "$out" != *"#$lg -> "* ]]'
o2=$(nof "$($B add Verify "T786 other repo" 2>&1)")
printf 'REFLECTION_ISSUE=OTHER/REPO#%s\n' "$o2" > "$T/refl2.env"
out=$(REFLECT_ENV=$T/refl2.env $B qa-backfill --dry-run 2>&1)
check "LG4 env names another repo: no skip (#786)" '[[ "$out" == *"#$o2 would"* ]]'
# #837: move skips close/reopen when the issue already is in that state.
n1=$($B add Queued "Skip reopen" 2>&1 | sed -n 's/.*#\([0-9]*\) .*/\1/p' | head -1)
: > /dev/null
before=$(calls | grep -c "^issue reopen")
$B move "$n1" Verify >/dev/null 2>&1
check "SR1 open issue moved to Verify: no issue reopen call (#837)" '[ "$(calls | grep -c "^issue reopen")" = "$before" ] && [ "$(state $n1)" = OPEN ]'
before=$(calls | grep -c "^issue close")
$B move "$n1" Done --user-asked >/dev/null 2>&1
check "SR2 open -> Done: one issue close call" '[ "$(calls | grep -c "^issue close")" = $((before+1)) ] && [ "$(state $n1)" = CLOSED ]'
before=$(calls | grep -c "^issue close")
$B move "$n1" Done --user-asked >/dev/null 2>&1
check "SR3 closed -> Done again: no second close call" '[ "$(calls | grep -c "^issue close")" = "$before" ]'
before=$(calls | grep -c "^issue reopen")
$B move "$n1" Queued >/dev/null 2>&1
check "SR4 closed -> Queued: reopened (one call)" '[ "$(calls | grep -c "^issue reopen")" = $((before+1)) ] && [ "$(state $n1)" = OPEN ]'
