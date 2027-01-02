#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034,SC2154
# #5098: a status note (board qa-note) that carries an older open
# ask's marker forward names that question in a "Still open:" line
# (first line of the ask, date, link); a note with its own ask is
# posted unchanged. Old ask on GitHub via fake gh; posts land in the
# secretary outbox (SECRETARY_DB) where we read them back.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
U=https://example.invalid/o/board/issues/7#c1
cat >"$T/gh" <<G
#!/bin/bash
case "\$*" in
  *comments*@json*) printf '%s\n' '{"body":"[claude] How to test #7: open the app.\nstep 2\n<!-- ask: ok|problem -->","created_at":"2026-12-31T10:00:00Z","html_url":"$U"}';;
  *comments*) echo '[{"body":"[L4 claude] old","created_at":"2026-12-31T10:00:00Z","user":{"login":"bot"}}]';;
  *) echo "[]";;
esac
G
printf '#!/bin/bash\nexit 0\n' >"$T/ok"
chmod +x "$T/gh" "$T/ok"
export GH=$T/gh BOARD_CMD=$T/ok CLAIM_GATE_HOOK=$T/ok
export SECRETARY=$D/tools/secretary SECRETARY_DB=$T/s.db REPO=o/board
export BOARD_CONFIG=$T/board.env BOARD_QA=$T/qa.tsv
export STATE_DIR=$T/state BREAK_GLASS_FILE=$T/none
export CLAUDE_AGENT=claude LINK_REPO=''
printf 'REPO=o/board\n' >"$T/board.env"
printf '7\t%s\tcard\n' "$(( $(date +%s) + 3600 ))" >"$T/qa.tsv"
last() { python3 -I -c 'import sqlite3,sys
print(sqlite3.connect(sys.argv[1]).execute(
 "SELECT body FROM outbox ORDER BY id DESC LIMIT 1").fetchone()[0])' "$T/s.db"; }
printf 'Still waiting for your check.\n' >"$T/n1"
"$D/tools/board" qa-note 7 -F "$T/n1" >"$T/o1" 2>&1
# shellcheck disable=SC2034  # rc is read inside chk eval
rc=$?; cat "$T/o1"; B=$(last); echo "$B"
chk "carried note posted" '[ $rc -eq 0 ]'
chk "Still-open line names the ask, date, link" \
  'grep -qxF "Still open: [claude] How to test #7: open the app., 2026-12-31, $U" <<<"$B"'
chk "marker after the Still-open line" \
  '[ "$(tail -n1 <<<"$B")" = "<!-- ask: ok|problem -->" ]'
printf 'Which view do you prefer? <!-- ask: list|grid -->\n' >"$T/n2"
"$D/tools/board" qa-note 7 -F "$T/n2" >"$T/o2" 2>&1; cat "$T/o2"
B=$(last); echo "$B"
chk "own-ask note unchanged (no Still-open line)" \
  '! grep -q "Still open:" <<<"$B" && grep -q "ask: list|grid" <<<"$B"'
echo "passed $P, failed $F"; [ $F = 0 ]
