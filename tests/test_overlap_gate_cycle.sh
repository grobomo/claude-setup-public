#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #4900: the After: gate never holds a card on a PR that can only
# clear after that card (case A: PR body waits on the card; case B: a
# takeover card and the PR it takes over). A plain overlap still holds.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/s"
cat >"$T/bin/gh" <<XX
#!/bin/bash
echo "\$*" >>"$T/gh.log"
if [ "\$1 \$2" = "issue edit" ]; then exit 0; fi
if [ "\$1 \$2" = "pr list" ]; then cat "$T/s/prlist" 2>/dev/null || exit 1; exit 0; fi
if [ "\$1 \$2" = "issue list" ]; then cat "$T/s/list"; exit 0; fi
f="$T/s/\$1-\$3"; [ -f "\$f" ] || exit 1; cat "\$f"
XX
printf '#!/bin/sh\ncat "%s/cards.json"\n' "$T" >"$T/bin/cards"
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
printf '#!/bin/sh\necho "$*" >>"%s/board.log"\n' "$T" >"$T/bin/board"
chmod +x "$T/bin/"*
export BOARD_BIN=$T/bin/board UNBLOCK_AFTER_CACHE=$T/after.json
export GH=$T/bin/gh SECRETARY=$T/bin/secretary CARDS_CMD=$T/bin/cards
export REPO=o/board PUBLIC_REPO=o/code BOARD_CONFIG=$T/none
st() { echo "{\"state\":\"$3\"}" >"$T/s/$1-$2"; }
# card 9 (title $1) blocked with reason $2; PR list $3
setup() { rm -f "$T"/s/* "$T"/*.log
  printf '[{"number":9,"state":"OPEN","title":"%s","labels":["blocked"]}]' "$1" >"$T/cards.json"
  printf '[{"number":9,"comments":[{"body":"Blocked: After: %s"}]}]' "$2" >"$T/s/list"
  printf '[%s]' "$3" >"$T/s/prlist"; }
pr() { printf '{"number":%s,"title":"%s","files":[{"path":"tools/x"}],"body":"%s"}' "$1" "$2" "$3"; }
go() { "$D/tools/unblock-cards" >/dev/null 2>&1; }
edits() { grep -c "issue edit 9 -R o/board --remove-label blocked" "$T/gh.log" 2>/dev/null || true; }

# Case A: PR 7 is stuck and its body says it waits on card 9
setup "dl: self review" "PR 7" "$(pr 7 '#5 x' 'After: #9 lands')"; st pr 7 OPEN; go
t "A PR waits on this card -> lifted, note names it" '[ "$(edits)" = 1 ] && grep -q "PR 7" "$T/say.log" && grep -q "can only clear after this card" "$T/say.log"'
# Case B: takeover card blocked on the PR it takes over
setup "Take over PR 7" "PR 3, PR 7" "$(pr 7 '#5 x' 'plain'),$(pr 3 '#6 y' 'plain')"; st pr 7 OPEN; st pr 3 MERGED; go
t "B takeover: its own PR does not hold it" '[ "$(edits)" = 1 ]'
# Takeover still waits on a DIFFERENT open PR
setup "Take over PR 7" "PR 3, PR 7" "$(pr 7 '#5 x' 'plain'),$(pr 3 '#6 y' 'plain')"; st pr 7 OPEN; st pr 3 OPEN; go
t "B2 takeover still held by another open PR" '[ "$(edits)" = 0 ]'
# Plain overlap must still block
setup "dl: plain" "PR 7" "$(pr 7 '#5 x' 'unrelated text, see #10')"; st pr 7 OPEN; go
t "C plain overlap still blocks" '[ "$(edits)" = 0 ]'
setup "Take over PR 8" "PR 7" "$(pr 7 '#5 x' 'plain')"; st pr 7 OPEN; go
t "C2 takeover of another PR does not free PR 7" '[ "$(edits)" = 0 ]'
# PR list unreadable: fail closed
setup "dl: self review" "PR 7" ""; rm -f "$T/s/prlist"; st pr 7 OPEN; go
t "D unreadable PR list -> stays held" '[ "$(edits)" = 0 ]'
# A body that names ANOTHER card does not count
setup "dl: x" "PR 7" "$(pr 7 '#5 x' 'After: #99')"; st pr 7 OPEN; go
t "E body names another card -> stays held" '[ "$(edits)" = 0 ]'
# After: pass: a Queued takeover card is not blocked on its own PR
rm -f "$T"/s/* "$T"/*.log "$T/after.json"
printf '[{"number":9,"state":"OPEN","status":"Queued","title":"Take over PR 7","updated":"u1","labels":[]}]' >"$T/cards.json"
echo "After: PR 7" >"$T/s/body-9"; st pr 7 OPEN; printf '[%s]' "$(pr 7 '#5 x' 'plain')" >"$T/s/prlist"; go
t "F After: pass does not block a takeover on its own PR" '[ ! -s "$T/board.log" ]'
# #5040 real case A: After: PR open, idle, body does not name the card
old=2020-01-01T00:00:00Z; new=$(date -u +%Y-%m-%dT%H:%M:%SZ)
stallpr() { printf '{"number":7,"title":"#5 x","files":[{"path":"tools/x"}],"body":"plain","updatedAt":"%s"}' "$1"; }
setup "dl: self review" "PR 7" "$(stallpr $old)"; st pr 7 OPEN; go
t "G idle After: PR, body silent -> held, one stall note" '[ "$(edits)" = 0 ] && [ "$(grep -c "After: stalled" "$T/say.log")" = 1 ]'
setup "dl: self review" "PR 7" "$(stallpr $old)"; st pr 7 OPEN
printf '[{"number":9,"comments":[{"body":"Blocked: After: PR 7"},{"body":"After: stalled: PR 7"}]}]' >"$T/s/list"; go
t "G2 note already posted -> none again" '[ ! -s "$T/say.log" ]'
setup "dl: self review" "PR 7" "$(stallpr $new)"; st pr 7 OPEN; go
t "G3 recently active After: PR -> no note" '[ ! -s "$T/say.log" ] && [ "$(edits)" = 0 ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
