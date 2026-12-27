#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/check-queued-cards (#338): fake board JSON, fake
# gh (merged PR list), fake board and secretary that log their calls.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
mkdir -p "$T/bin" "$T/st"
cat >"$T/bin/gh" <<EOF2
#!/bin/bash
echo "\$*" >>"$T/gh.log"
[ "\$1 \$2" = "pr list" ] && cat "$T/prs.json"
EOF2
printf '#!/bin/sh\ncat "%s/cards.json"\n' "$T" >"$T/bin/cards"
printf '#!/bin/sh\necho "$*" >>"%s/board.log"\nexit "${BOARD_RC:-0}"\n' "$T" >"$T/bin/board"
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\nexit "${SAY_RC:-0}"\n' "$T" >"$T/bin/secretary"
chmod +x "$T/bin/"*
export GH=$T/bin/gh BOARD=$T/bin/board SECRETARY=$T/bin/secretary
export CARDS_CMD=$T/bin/cards STATE_DIR=$T/st REPO=o/p
export NOW=1000000
reset() {
  rm -f "$T"/*.log "$T/st/"*
  echo '[]' >"$T/prs.json"
  echo '[{"number":282,"status":"Queued","labels":["manager"]},
        {"number":300,"status":"Queued","labels":[]},
        {"number":301,"status":"Now","labels":[]}]' >"$T/cards.json"
}
go() { out=$("$D/tools/check-queued-cards" "$@" 2>&1); rc=$?; }
says() { [ "$( ( cat "$T/say.log" 2>/dev/null || true ) | wc -l)" = "$1" ]; }

# #1499: an unlabeled Queued card is the router's (held_back rule): never
# alerted, never verified here. Only a held card (manager) is checked.
reset; go
NOW=$((1000000+7300)) go
t "#1499 unlabeled card over 2h: no alert (worker card)" 'says 0'
echo '[{"number":282,"status":"Queued","labels":["manager"]}]' >"$T/cards.json"
NOW=$((1000000+9000)) go
t "manager label: no alert" 'says 0 && ! echo "$out" | grep -qi alert'
reset; echo '[{"number":282,"status":"Queued","labels":["blocked"]}]' >"$T/cards.json"; go
NOW=$((1000000+8000)) go
t "blocked label: no alert" 'says 0'
reset; NOW=$((1000000+8000)) go --dry-run
t "dry run: no alert, no state" 'says 0 && [ ! -e "$T/st/queue-check.json" ] '

# merged PR -> Verify
reset
echo '[{"number":10,"title":"#282 Focus button (#120)","url":"https://example.test/o/p/pull/10"},
      {"number":11,"title":"Fix thing for #301","url":"https://example.test/o/p/pull/11"},
      {"number":12,"title":"#300x nope","url":"https://example.test/o/p/pull/12"}]' >"$T/prs.json"
echo '[{"number":282,"status":"Queued","labels":["manager"]},
      {"number":301,"status":"Queued","labels":[]}]' >"$T/cards.json"
go
t "merged PR title #N: card moved to Verify" 'grep -q "^verify 282 merged: https://example.test/o/p/pull/10 --no-test router: merged PR$" "$T/board.log"'
t "only leading #N matches" '[ "$(wc -l <"$T/board.log")" = 1 ]'
t "gh asked for merged PRs" 'grep -q -- "--state merged" "$T/gh.log"'
t "verified card never alerted" 'NOW=$((1000000+9000)) go; says 0'
reset; echo '[{"number":10,"title":"#301 x","url":"u"},
  {"number":11,"title":"#282 y","url":"u2"}]' >"$T/prs.json"
echo '[{"number":301,"status":"Queued","labels":[]},
      {"number":282,"status":"Queued","labels":["manager"]}]' >"$T/cards.json"; go
t "#1499 unlabeled (worker) card + merged PR: stays Queued" '! grep -q "^verify 301" "$T/board.log"'
t "#1499 manager card + merged PR: Verify" 'grep -q "^verify 282 " "$T/board.log"'
reset; echo '[{"number":10,"title":"#282 x","url":"u"}]' >"$T/prs.json"; go --dry-run
t "dry run: no verify" '[ ! -e "$T/board.log" ] && grep -q "would move" <<<"$out"'
reset; echo '[{"number":10,"title":"#301 x","url":"u"}]' >"$T/prs.json"; go
t "merged PR but card not Queued: untouched" '[ ! -e "$T/board.log" ]'
reset; echo '[{"number":10,"title":"#282 x","url":"u"}]' >"$T/prs.json"; BOARD_RC=1 go
t "verify fails: reported, exit 0" '[ $rc = 0 ] && grep -q "verify failed" <<<"$out"'

# #592: closed cards are tidied, never alerted
reset; echo '[{"number":560,"status":"Queued","state":"CLOSED","labels":[]},
  {"number":561,"status":"Done","state":"CLOSED","labels":[]},
  {"number":562,"status":"Queued","state":"OPEN","labels":[]}]' >"$T/cards.json"
go; NOW=$((1000000+8000)) go
t "#592 closed Queued card: moved to Done" 'grep -q "^move 560 Done" "$T/board.log"'
t "#592 closed Done card: untouched" '! grep -q "561" "$T/board.log"'
t "#592 closed card: no alert" 'says 0'
reset; echo '[{"number":560,"status":"Queued","state":"CLOSED","labels":[]}]' >"$T/cards.json"
go --dry-run
t "#592 dry run: would move, no call" '[ ! -e "$T/board.log" ] && grep -q "would move to Done" <<<"$out"'
BOARD_RC=1 go
t "#592 move fails: reported, exit 0" '[ $rc = 0 ] && grep -q "move failed" <<<"$out"'

# #675: a parent with an open sub-card is never alerted
reset
echo '[{"number":636,"status":"Queued","state":"OPEN","title":"Big","labels":[]},
      {"number":63,"status":"Queued","state":"OPEN","title":"Small","labels":[]},
      {"number":660,"status":"Now","state":"OPEN","title":"X (part of #636)","labels":[]}]' >"$T/cards.json"
go
NOW=$((1000000+9000)) go
t "#675 parent of open sub-card: no alert" '! grep -q "#636" "$T/say.log"'
t "#675 #63 is not alerted either (#1499: worker card)" 'says 0'

reset; touch "$T/st/STOP-ALL"; go
t "STOP-ALL: nothing" '[ $rc = 0 ] && [ ! -e "$T/gh.log" ]'
reset; echo oops >"$T/cards.json"; go
t "board JSON broken: exit 1" '[ $rc = 1 ]'
reset; echo oops >"$T/prs.json"; go
t "gh broken: exit 1" '[ $rc = 1 ]'
reset; go extra; t "usage: exit 2" '[ $rc = 2 ]'
reset; REPO='bad repo' BOARD_CONFIG=/nonexistent go
t "bad repo: exit 2" '[ $rc = 2 ]'

# #842: the board read accepts a copy up to TICK_CARDS_TTL old
printf '#!/bin/sh\necho "$BOARD_CARDS_TTL" >"%s/ttl"\ncat "%s/cards.json"\n' "$T" "$T" >"$T/bin/cards2"
chmod +x "$T/bin/cards2"
reset; CARDS_CMD=$T/bin/cards2 go
t "#842 cards read sets BOARD_CARDS_TTL 120" '[ "$(cat "$T/ttl")" = 120 ]'
reset; TICK_CARDS_TTL=45 CARDS_CMD=$T/bin/cards2 go
t "#842 TICK_CARDS_TTL overrides" '[ "$(cat "$T/ttl")" = 45 ]'

# #3600: the router's saved cards list (cards-json-cache.json) is used while
# it is younger than TICK_CARDS_TTL; else the board is read.
printf '#!/bin/sh\necho x >>"%s/cards-calls.log"\ncat "%s/cards.json"\n' "$T" "$T" >"$T/bin/cards3"
chmod +x "$T/bin/cards3"
saved() { # AGE_S CONTENT
  printf '%s' "$2" >"$T/st/cards-json-cache.json"
  touch -d "@$((NOW - $1))" "$T/st/cards-json-cache.json"
}
calls() { [ "$( ( cat "$T/cards-calls.log" 2>/dev/null || true ) | wc -l)" = "$1" ]; }
reset; echo '[]' >"$T/cards.json"
echo '[{"number":10,"title":"#282 x","url":"u"}]' >"$T/prs.json"
saved 60 '[{"number":282,"status":"Queued","labels":["manager"]}]'
CARDS_CMD=$T/bin/cards3 go
t "#3600 saved list 60 s old: verify from it, board not read" 'calls 0 && grep -q "^verify 282 " "$T/board.log"'
reset; echo '[{"number":282,"status":"Queued","labels":["manager"]}]' >"$T/cards.json"
echo '[{"number":10,"title":"#282 x","url":"u"}]' >"$T/prs.json"
saved 200 '[]'
CARDS_CMD=$T/bin/cards3 go
t "#3600 saved list 200 s old (TTL 120): board read once" 'calls 1 && grep -q "^verify 282 " "$T/board.log"'
reset; echo '[{"number":282,"status":"Queued","labels":["manager"]}]' >"$T/cards.json"
echo '[{"number":10,"title":"#282 x","url":"u"}]' >"$T/prs.json"
saved 60 '{"number":282}'
CARDS_CMD=$T/bin/cards3 go
t "#3600 saved list not a JSON list: board read once" 'calls 1 && grep -q "^verify 282 " "$T/board.log"'
reset; echo '[{"number":282,"status":"Queued","labels":["manager"]}]' >"$T/cards.json"
saved 60 '[]'
CARDS_CMD=$T/bin/cards3 TICK_CARDS_TTL=30 go
t "#3600 TICK_CARDS_TTL 30 and list 60 s old: board read" 'calls 1'
reset; echo '[{"number":560,"status":"Queued","state":"CLOSED","labels":[]}]' >"$T/st/cards-json-cache.json"
touch -d "@$((NOW - 60))" "$T/st/cards-json-cache.json"
CARDS_CMD=$T/bin/cards3 go
t "#3600 alert/tidy actions come from the saved list" 'calls 0 && grep -q "^move 560 Done" "$T/board.log"'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
