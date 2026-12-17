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
  echo '[{"number":282,"status":"Queued","labels":[]},
        {"number":300,"status":"Queued","labels":["worker-ok"]},
        {"number":301,"status":"Now","labels":[]}]' >"$T/cards.json"
}
go() { out=$("$D/tools/check-queued-cards" "$@" 2>&1); rc=$?; }
says() { [ "$( ( cat "$T/say.log" 2>/dev/null || true ) | wc -l)" = "$1" ]; }

reset; go
t "first sight: no alert yet" '[ $rc = 0 ] && says 0'
NOW=$((1000000+7000)) go
t "under 2h: no alert" 'says 0'
NOW=$((1000000+7300)) go
t "over 2h without worker-ok: one alert" 'says 1 && grep -q "^add-local alert .*#282" "$T/say.log"'
t "alert names only the stuck card" '! grep -q "#300\|#301" "$T/say.log"'
NOW=$((1000000+9000)) go
t "next tick: not alerted twice" 'says 1'

reset; go; echo '[{"number":282,"status":"Queued","labels":["worker-ok"]}]' >"$T/cards.json"
NOW=$((1000000+8000)) go
t "got the label: no alert" 'says 0'
echo '[{"number":282,"status":"Queued","labels":[]}]' >"$T/cards.json"
NOW=$((1000000+9000)) go
t "label gone again: clock restarted" 'says 0'

reset; go; echo '[{"number":282,"status":"Now","labels":[]}]' >"$T/cards.json"
NOW=$((1000000+8000)) go
echo '[{"number":282,"status":"Queued","labels":[]}]' >"$T/cards.json"
NOW=$((1000000+8100)) go
t "left Queued and came back: clock restarted" 'says 0'

reset; go; echo '[{"number":282,"status":"Queued","labels":["blocked"]}]' >"$T/cards.json"
NOW=$((1000000+8000)) go
t "blocked label: no alert" 'says 0'

reset; echo '[{"number":1101,"status":"Queued","labels":["manager"]}]' >"$T/cards.json"; go
NOW=$((1000000+8000)) go
t "manager label (from first sight): no alert, no secretary call" 'says 0 && ! echo "$out" | grep -qi alert'
NOW=$((1000000+9000)) go --dry-run
t "manager label: dry run prints no would-alert line" '! echo "$out" | grep -qi "would alert"'

reset; go; SAY_RC=1 NOW=$((1000000+8000)) go
t "alert fails: retried next tick" 'says 1'
NOW=$((1000000+8100)) go
t "retry posts once more" 'says 2'
NOW=$((1000000+8200)) go
t "then stops" 'says 2'

reset; QUEUE_ALERT_HOURS=1 go; QUEUE_ALERT_HOURS=1 NOW=$((1000000+3700)) go
t "QUEUE_ALERT_HOURS=1 is honoured" 'says 1'

reset; NOW=$((1000000+8000)) go --dry-run
t "dry run: no alert, no state" 'says 0 && [ ! -e "$T/st/queue-check.json" ] '

# merged PR -> Verify
reset
echo '[{"number":10,"title":"#282 Focus button (#120)","url":"https://example.test/o/p/pull/10"},
      {"number":11,"title":"Fix thing for #301","url":"https://example.test/o/p/pull/11"},
      {"number":12,"title":"#300x nope","url":"https://example.test/o/p/pull/12"}]' >"$T/prs.json"
echo '[{"number":282,"status":"Queued","labels":[]},
      {"number":301,"status":"Queued","labels":["worker-ok"]}]' >"$T/cards.json"
go
t "merged PR title #N: card moved to Verify" 'grep -q "^verify 282 merged: https://example.test/o/p/pull/10 --no-test router: merged PR$" "$T/board.log"'
t "only leading #N matches" '[ "$(wc -l <"$T/board.log")" = 1 ]'
t "gh asked for merged PRs" 'grep -q -- "--state merged" "$T/gh.log"'
t "verified card never alerted" 'NOW=$((1000000+9000)) go; says 0'
reset; echo '[{"number":10,"title":"#301 x","url":"u"},
  {"number":11,"title":"#282 y","url":"u2"}]' >"$T/prs.json"
echo '[{"number":301,"status":"Queued","labels":["worker-ok"]},
      {"number":282,"status":"Queued","labels":[]}]' >"$T/cards.json"; go
t "#488 worker-ok + merged PR: stays Queued" '! grep -q "^verify 301" "$T/board.log"'
t "#488 no worker-ok + merged PR: Verify" 'grep -q "^verify 282 " "$T/board.log"'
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
t "#592 closed card: no alert; open one still alerts" 'says 1 && grep -q "#562" "$T/say.log" && ! grep -q "#560" "$T/say.log"'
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
t "#675 #63 is not matched by #636" 'says 1 && grep -q "#63 " "$T/say.log"'
echo '[{"number":636,"status":"Queued","state":"OPEN","title":"Big","labels":[]},
      {"number":660,"status":"Done","state":"CLOSED","title":"X (part of #636)","labels":[]}]' >"$T/cards.json"
NOW=$((1000000+20000)) go
NOW=$((1000000+30000)) go
t "#675 sub-card closed: parent alerts again" 'grep -q "#636" "$T/say.log"'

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

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
