#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/unblock-cards (#445): fake gh (issue/PR state and
# comments from files), fake board JSON and secretary.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/s"
# gh issue|pr view N -R REPO --json state|comments ; gh issue edit ...
cat >"$T/bin/gh" <<XEOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
if [ "\$1 \$2" = "issue edit" ]; then exit 0; fi
if [ "\$1" = api ]; then cat "$T/s/body-\${2##*/}" 2>/dev/null || exit 1; exit 0; fi
if [ "\$1 \$2" = "pr list" ]; then cat "$T/s/prlist" 2>/dev/null || exit 1; exit 0; fi
if [ "\$1 \$2" = "issue list" ]; then cat "$T/s/list" 2>/dev/null || exit 1; exit 0; fi
kind=\$1 n=\$3
f="$T/s/\$kind-\$n"
[ -f "\$f" ] || exit 1
cat "\$f"
XEOF
printf '#!/bin/sh\ncat "%s/cards.json"\n' "$T" >"$T/bin/cards"
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
printf '#!/bin/sh\necho "$*" >>"%s/board.log"\n' "$T" >"$T/bin/board"
chmod +x "$T/bin/"*
export BOARD_BIN=$T/bin/board UNBLOCK_AFTER_CACHE=$T/after.json
export GH=$T/bin/gh SECRETARY=$T/bin/secretary CARDS_CMD=$T/bin/cards
export REPO=o/board PUBLIC_REPO=o/code BOARD_CONFIG=$T/none
st() { echo "{\"state\":\"$3\"}" >"$T/s/$1-$2"; }   # kind N STATE
cm() { printf '[{"number":%s,"comments":[%s]}]' "$1" "$2" >"$T/s/list"; }  # N JSON
c() { printf '{"body":"%s"}' "$1"; }
reset() { rm -f "$T"/s/* "$T"/*.log; echo '[{"number":9,"state":"OPEN","labels":["blocked"]}]' >"$T/cards.json"; }
go() { OUT=$("$D/tools/unblock-cards" "$@" 2>&1); RC=$?; }
edits() { grep -c "issue edit 9 -R o/board --remove-label blocked" "$T/gh.log" 2>/dev/null || true; }

reset; cm 9 "$(c 'Blocked: waits on #3 and PR 7')"; st issue 3 CLOSED; st pr 7 MERGED; go
t "U1 all closed or merged -> label removed, one note" '[ $RC = 0 ] && [ "$(edits)" = 1 ] && [ "$(wc -l <"$T/say.log")" = 1 ] && grep -q "Unblocked: #3, PR 7" "$T/say.log"'
reset; cm 9 "$(c 'Blocked: waits on #3 and PR 7')"; st issue 3 CLOSED; st pr 7 OPEN; go
t "U2 one PR still open -> stays blocked, no note" '[ "$(edits)" = 0 ] && [ ! -e "$T/say.log" ]'
reset; cm 9 "$(c 'Blocked: waits on #3')"; st issue 3 OPEN; go
t "U3 open card blocker -> stays" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'just a comment, see #3')"; st issue 3 CLOSED; go
t "U4 no Blocked: comment -> untouched" '[ "$(edits)" = 0 ] && [ ! -e "$T/say.log" ]'
reset; cm 9 "$(c 'Blocked: waits on someone')"; go
t "U5 Blocked: with no reference -> untouched" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'Blocked: waits on #3'),$(c 'Blocked: now waits on #4')"; st issue 3 CLOSED; st issue 4 OPEN; go
t "U6 only the NEWEST Blocked: comment counts" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'Blocked: waits on #3'),$(c 'Blocked: now waits on #4')"; st issue 3 OPEN; st issue 4 CLOSED; go
t "U7 older (stale) blocker open is ignored" '[ "$(edits)" = 1 ]'
reset; cm 9 "$(c 'Blocked: waits on #3\n\nEvidence:\n1. o/r#99 PR 98')"; st issue 3 CLOSED; go
t "U2225 Evidence refs are not blockers (#2225)" '[ "$(edits)" = 1 ] && ! grep -q "99\\|98" "$T/gh.log"'
reset; cm 9 "$(c 'Blocked: waits on PR #7')"; st pr 7 MERGED; go
t "U8 'PR #N' is looked up as a PR, not a card" '[ "$(edits)" = 1 ] && grep -q "^pr view 7 -R o/code" "$T/gh.log" && ! grep -q "^issue view 7" "$T/gh.log"'
reset; cm 9 "$(c 'Blocked: waits on #3')"; go
t "U9 lookup fails -> fail closed, stays blocked" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c '[L4 claude] Blocked: waits on #3')"; st issue 3 CLOSED; go
t "U10 secretary speaker prefix before Blocked: is accepted" '[ "$(edits)" = 1 ]'
reset; cm 9 "$(c 'Blocked: waits on #3')"; st issue 3 CLOSED; go --dry-run
t "U11 --dry-run: says it would, changes nothing" '[[ $OUT == *"would unblock"* ]] && [ "$(edits)" = 0 ] && [ ! -e "$T/say.log" ]'
reset; echo '[{"number":9,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"; cm 9 "$(c 'Blocked: waits on #3')"; st issue 3 CLOSED; go
t "U12 card without the blocked label -> untouched" '[ ! -e "$T/gh.log" ]'
reset; cm 9 "$(c 'Blocked: waits on #3')"; st issue 3 CLOSED
printf '[{"number":9,"state":"OPEN","labels":["blocked"]},{"number":8,"state":"OPEN","labels":["blocked"]}]' >"$T/cards.json"
printf '[{"number":9,"comments":[%s]},{"number":8,"comments":[%s]}]' "$(c 'Blocked: waits on #3')" "$(c 'Blocked: waits on #3')" >"$T/s/list"; go
t "U13 two blocked cards: ONE issue list, no issue view of a card, blocker looked up once" '[ "$(grep -c "^issue list -R o/board --label blocked --state open" "$T/gh.log")" = 1 ] && ! grep -q "^issue view [89] " "$T/gh.log" && [ "$(grep -c "^issue view 3 " "$T/gh.log")" = 1 ] && [ "$(grep -c "remove-label blocked" "$T/gh.log")" = 2 ]'
reset; rm -f "$T/s/list"; go
t "U14 blocked list unreadable -> exit 1, nothing changed" '[ $RC = 1 ] && [ "$(edits)" = 0 ]'
reset; printf '[{"number":5,"comments":[]}]' >"$T/s/list"; go
t "U15 card missing from the list -> left blocked" '[ "$(edits)" = 0 ] && [[ $OUT == *"left blocked"* ]]'
# #915: a card blocker in Verify or Done on the board counts as done
bc() { printf '[{"number":9,"state":"OPEN","labels":["blocked"]},{"number":3,"state":"OPEN","status":"%s","labels":[]},{"number":4,"state":"OPEN","status":"%s","labels":[]}]' "$1" "$2" >"$T/cards.json"; }  # status of #3 #4
reset; bc Verify Now; cm 9 "$(c 'Blocked: waits on #3')"; st issue 3 OPEN; go
t "U16 blocker open but in Verify -> lifted, note names it" '[ "$(edits)" = 1 ] && grep -q "Verify/Done: #3" "$T/say.log" && ! grep -q "^issue view 3" "$T/gh.log"'
reset; bc Done Now; cm 9 "$(c 'Blocked: waits on #3')"; st issue 3 OPEN; go
t "U17 blocker in Done -> lifted" '[ "$(edits)" = 1 ]'
for s in Queued Now; do
reset; bc $s Now; cm 9 "$(c 'Blocked: waits on #3')"; st issue 3 OPEN; go
t "U18 blocker open in $s -> stays blocked" '[ "$(edits)" = 0 ] && [ ! -e "$T/say.log" ]'
done
reset; bc Verify Now; cm 9 "$(c 'Blocked: waits on #3 and #4')"; st issue 3 OPEN; st issue 4 OPEN; go
t "U19 mixed: one Verify, one Now -> stays blocked" '[ "$(edits)" = 0 ]'
reset; bc Verify Now; cm 9 "$(c 'Blocked: waits on #3 and #4')"; st issue 4 CLOSED; go
t "U20 one Verify, one closed -> lifted" '[ "$(edits)" = 1 ] && grep -q "Verify/Done: #3\." "$T/say.log"'
# #1005: a router "Unblocked:" note newer than the newest Blocked: means
# that reason was used; the label is a new block whose reason is pending
UN='[L4 router] Unblocked: #3 closed or merged.'
reset; cm 9 "$(c 'Blocked: waits on #3'),$(c "$UN")"; st issue 3 CLOSED; go
t "U21 Unblocked note after the old reason, no new one yet -> stays blocked" '[ "$(edits)" = 0 ] && [ ! -e "$T/say.log" ]'
reset; cm 9 "$(c 'Blocked: waits on #3'),$(c "$UN"),$(c 'Blocked: now waits on #4')"; st issue 3 CLOSED; st issue 4 CLOSED; go
t "U22 then a new reason naming a done card -> lifted" '[ "$(edits)" = 1 ] && grep -q "Unblocked: #4 " "$T/say.log"'
reset; cm 9 "$(c 'Blocked: waits on #3'),$(c "$UN"),$(c 'Blocked: now waits on #4')"; st issue 3 CLOSED; st issue 4 OPEN; go
t "U23 then a new reason naming an open card -> stays blocked" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'Blocked: waits on #3'),$(c 'Unblocked: #3 closed or merged.')"; st issue 3 CLOSED; go
t "U24 untagged Unblocked: line also counts" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'Blocked: waits on #3'),$(c 'not Unblocked: yet, see #3')"; st issue 3 CLOSED; go
t "U25 Unblocked: mid-line is not a note -> lifted" '[ "$(edits)" = 1 ]'
# #4582: an After: hold ends when the card's own PR shares no file
pl() { printf '[%s]' "$1" >"$T/s/prlist"; }
pr() { printf '{"number":%s,"title":"%s","files":[%s]}' "$1" "$2" "$3"; }  # N TITLE FILES
fl() { local o="" f; for f in "$@"; do o="$o{\"path\":\"$f\"},"; done; printf '%s' "${o%,}"; }
AB='Blocked: After: PR 7'
reset; cm 9 "$(c "$AB")"; st pr 7 OPEN; pl "$(pr 7 '#5 x' "$(fl tools/a)"),$(pr 30 '#9 mine' "$(fl tools/b)")"; go
t "L1 own PR shares no file -> lifted, note says why" '[ "$(edits)" = 1 ] && grep -q "shares no file" "$T/say.log"'
reset; cm 9 "$(c "$AB")"; st pr 7 OPEN; pl "$(pr 7 '#5 x' "$(fl tools/a tools/b)"),$(pr 30 '#9 mine' "$(fl tools/b)")"; go
t "L2 shared file -> stays held" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c "$AB")"; st pr 7 OPEN; pl "$(pr 7 '#5 x' "$(fl wiki/README.md)"),$(pr 30 '#9 mine' "$(fl wiki/README.md tools/b)")"; go
t "L3 only a SHARED_INDEX file in common -> lifted" '[ "$(edits)" = 1 ]'
reset; cm 9 "$(c "$AB")"; st pr 7 OPEN; pl "$(pr 7 '#5 x' "$(fl tools/a)")"; go
t "L4 card has no open PR -> stays held" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c "$AB")"; st pr 7 OPEN; rm -f "$T/s/prlist"; go
t "L5 PR list unreadable -> stays held" '[ "$(edits)" = 0 ]'
BIG=$(fl $(seq -f "tools/f%g" 1 100))
reset; cm 9 "$(c "$AB")"; st pr 7 OPEN; pl "$(pr 7 '#5 x' "$BIG"),$(pr 30 '#9 mine' "$(fl tools/b)")"; go
t "L6 blocker PR lists 100 files -> stays held" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'Blocked: waits on PR 7')"; st pr 7 OPEN; pl "$(pr 7 '#5 x' "$(fl tools/a)"),$(pr 30 '#9 mine' "$(fl tools/b)")"; go
t "L7 not an After: reason -> stays held" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'Blocked: After: #3 and PR 7')"; st issue 3 OPEN; st pr 7 OPEN; pl "$(pr 7 '#5 x' "$(fl tools/a)"),$(pr 30 '#9 mine' "$(fl tools/b)")"; go
t "L8 open card blocker too -> stays held" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c "$AB")"; st pr 7 OPEN; pl "$(pr 7 '#5 x' "$(fl tools/a)"),$(pr 30 '#9 mine' "$(fl tools/b)")"; go --dry-run
t "L9 --dry-run: would unblock, no change" '[[ $OUT == *"would unblock"* ]] && [ "$(edits)" = 0 ]'
# #1336: "After: #N / PR N" in a Queued card body blocks it until done
aft() { rm -f "$T"/s/* "$T"/*.log "$T/after.json"; : >"$T/board.log"; upd 2026-12-01
  echo '[{"number":20,"status":"Queued","state":"OPEN","updated":"'"$U"'","labels":['"${2:-}"']}]' >"$T/cards.json"
  printf '%b' "$1" >"$T/s/body-20"; }
upd() { U=$1; sed -i "s/\"updated\":\"[^\"]*\"/\"updated\":\"$U\"/" "$T/cards.json" 2>/dev/null; }
fetches() { grep -c "^api repos/o/board/issues/20 " "$T/gh.log"; }
blocks() { grep -c "^block 20 " "$T/board.log"; }
aft 'Plan: x\nafter: PR 44 and #3'; st pr 44 OPEN; st issue 3 CLOSED; go
t "A1 After: open PR -> one board block, refs named" '[ "$(blocks)" = 1 ] && grep -q "^block 20 After: #3, PR 44$" "$T/board.log" && [[ $OUT == *"#20: blocked (After: #3, PR 44 not done)"* ]]'
aft 'After: PR 44'; st pr 44 MERGED; go
t "A2 After: merged PR -> no block, no line" '[ "$(blocks)" = 0 ] && [[ $OUT != *"#20"* ]]'
aft 'Plan: no deps, see #3'; st issue 3 OPEN; go
t "A3 no After: line -> unchanged" '[ "$(blocks)" = 0 ] && [ -z "$OUT" ]'
aft 'After: #3'; go
t "A4 lookup error -> held, no block" '[ "$(blocks)" = 0 ] && [[ $OUT == *"#20: held (After: lookup failed"* ]]'
aft 'After: #3' '"blocked"'; st issue 3 OPEN; cm 20 "$(c 'Blocked: After: #3')"; go
t "A5 already blocked -> no second block call" '[ "$(blocks)" = 0 ]'
aft 'After: #3'; rm -f "$T/s/body-20"; go
t "A6 body unreadable -> held, not cached" '[ "$(blocks)" = 0 ] && [[ $OUT == *"#20: held"* ]] && ! grep -q 20 "$T/after.json" 2>/dev/null'
aft 'After: #3'; st issue 3 OPEN; go --dry-run
t "A7 --dry-run prints the block line, calls nothing" '[[ $OUT == *"#20: would block (After: #3)"* ]] && [ "$(blocks)" = 0 ]'
aft 'After: #3'; echo '[{"number":20,"status":"Queued","state":"OPEN","labels":[]},{"number":3,"status":"Verify","state":"OPEN","labels":[]}]' >"$T/cards.json"; go
t "A8 ref card in Verify counts as done (no gh lookup)" '[ "$(blocks)" = 0 ] && [[ $OUT != *held* ]]'
# #1374: bodies are read only when the card's `updated` changed
aft 'After: #3'; st issue 3 OPEN; go --dry-run; : >"$T/gh.log"; go --dry-run
t "A9 second tick, no change -> no body fetch, still would block" '[ "$(fetches)" = 0 ] && [[ $OUT == *"#20: would block (After: #3)"* ]]'
printf 'no deps' >"$T/s/body-20"; upd 2026-12-02; : >"$T/gh.log"; go --dry-run
t "A10 updated changed -> one fetch, new text used" '[ "$(fetches)" = 1 ] && [ -z "$OUT" ]'
: >"$T/gh.log"; go --dry-run
t "A11 then cached again -> no fetch" '[ "$(fetches)" = 0 ]'
# #3523: a slow lookup holds only its card
reset; printf '[{"number":9,"state":"OPEN","labels":["blocked"]},{"number":8,"state":"OPEN","labels":["blocked"]}]' >"$T/cards.json"
printf '[{"number":9,"comments":[%s]},{"number":8,"comments":[%s]}]' "$(c 'Blocked: waits on #3 and #4')" "$(c 'Blocked: waits on #5')" >"$T/s/list"
st issue 3 CLOSED; st issue 4 CLOSED; st issue 5 CLOSED
sed -i 's|^kind=|[ "\$3" = 4 ] \&\& sleep 10\nkind=|' "$T/bin/gh"
UNBLOCK_GH_TIMEOUT=2 go
t "T1 slow lookup -> card held, no Traceback, other card unblocked, exit 0" '[ $RC = 0 ] && [[ $OUT == *"#9: held (blocker lookup timed out)"* ]] && [[ $OUT != *Traceback* ]] && [[ $OUT == *"#8: unblocked"* ]]'
t "T2 UNBLOCK_GH_TIMEOUT unset -> 60 s" 'grep -q "timeout=gh_timeout()" "$D/tools/unblock-cards" && [ "$(env -u UNBLOCK_GH_TIMEOUT python3 -I -c "import importlib.machinery as m,importlib.util as u;l=m.SourceFileLoader(\"x\",\"$D/tools/unblock-cards\");sp=u.spec_from_loader(\"x\",l);o=u.module_from_spec(sp);l.exec_module(o);print(int(o.gh_timeout()))")" = 60 ]'
# #3803: board read times out / fails -> hold all Queued cards
SAVE=$CARDS_CMD
printf '#!/bin/sh\nsleep 10\n' >"$T/bin/slowcards"; chmod +x "$T/bin/slowcards"
printf '#!/bin/sh\nexit 1\n' >"$T/bin/badcards"; chmod +x "$T/bin/badcards"
CARDS_CMD=$T/bin/slowcards UNBLOCK_GH_TIMEOUT=1 go
t "B1 board read timeout -> held all, no Traceback, exit 1 (#3810)" '[ $RC = 1 ] && [[ $OUT == *"after: held all"* ]] && [[ $OUT != *Traceback* ]]'
CARDS_CMD=$T/bin/badcards go
t "B2 board read exits 1 -> held all, exit 1" '[ $RC = 1 ] && [[ $OUT == *"after: held all"* ]]'
CARDS_CMD=$SAVE
# #3810: the router's fresh copy
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR"; CP=$STATE_DIR/cards-json-cache.json
printf '#!/bin/sh\nexit 9\n' >"$T/bin/nocall"; chmod +x "$T/bin/nocall"
reset; cm 9 "$(c 'Blocked: waits on #3')"; st issue 3 CLOSED; cp "$T/cards.json" "$CP"
CARDS_CMD=$T/bin/nocall go
t "C1 fresh copy -> read, board never called, unblocked" '[ $RC = 0 ] && [ "$(edits)" = 1 ]'
touch -d '-200 seconds' "$CP"; : >"$T/gh.log"
CARDS_CMD=$T/bin/slowcards UNBLOCK_GH_TIMEOUT=1 go
t "C2 older copy + slow board -> copy used, one age line" '[ $RC = 0 ] && [ "$(edits)" = 1 ] && [ "$(grep -c "s old" <<<"$OUT")" = 1 ] && [[ $OUT == *"200 s old"* ]]'
touch -d '-700 seconds' "$CP"
CARDS_CMD=$T/bin/slowcards UNBLOCK_GH_TIMEOUT=1 go
t "C3 no usable copy + slow board -> board unreadable, timed out, exit 1" '[ $RC = 1 ] && [[ $OUT == *"board unreadable"* ]] && [[ $OUT == *"timed out"* ]] && [[ $OUT != *Traceback* ]]'
unset STATE_DIR; CARDS_CMD=$SAVE
# #4948: a wait on a delegate key lifts when its ledger row is done
SD=$T/dlst; mkdir -p "$SD"
printf '{"key":"dl-aaaaaaaa","t":1,"text":"x"}\n{"key":"dl-bbbbbbbb","t":1,"text":"y"}\n{"key":"dl-bbbbbbbb","t":2,"done":true}\n' >"$SD/delegate.jsonl"
reset; cm 9 "$(c 'Blocked: waits on dl-aaaaaaaa')"; STATE_DIR=$SD go
t "U-dl1 open key -> stays blocked" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'Blocked: waits on dl-bbbbbbbb')"; STATE_DIR=$SD go
t "U-dl2 done key -> label removed, note names key" '[ "$(edits)" = 1 ] && grep -q "Unblocked: dl-bbbbbbbb" "$T/say.log"'
reset; cm 9 "$(c 'Blocked: waits on dl-cccccccc')"; STATE_DIR=$SD go
t "U-dl3 unknown key -> stays blocked" '[ "$(edits)" = 0 ]'
reset; cm 9 "$(c 'Blocked: waits on dl-bbbbbbbb and #3')"; st issue 3 OPEN; STATE_DIR=$SD go
t "U-dl4 done key plus open card -> stays" '[ "$(edits)" = 0 ]'
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
