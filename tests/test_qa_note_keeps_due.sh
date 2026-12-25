#!/bin/bash
# shellcheck disable=SC2016,SC2034
# #2825: a 24 h status note (board qa-note) on a card in the QA watch
# carries the old ok|problem marker; secretary say must not run
# board verify again (that set a new 48 h due, so the watch never
# ended). A card with no watch row still gets board verify.
# Real board qa-note -> real secretary say; board verify/move are
# logged by a fake BOARD_CMD. S=path overrides the secretary.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/secretary"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
printf '#!/bin/bash\necho "[]"\n' >"$T/gh"
printf '#!/bin/bash\necho "$*" >>"%s/board.log"\n' "$T" >"$T/fb"
printf '#!/bin/bash\nexit 0\n' >"$T/judge"
chmod +x "$T/gh" "$T/fb" "$T/judge"
export GH=$T/gh BOARD_CMD=$T/fb CLAIM_GATE_HOOK=$T/judge
export SECRETARY=$S SECRETARY_DB=$T/s.db REPO=o/board
export BOARD_CONFIG=$T/board.env BOARD_QA=$T/qa.tsv
export STATE_DIR=$T/state BREAK_GLASS_FILE=$T/none
export CLAUDE_AGENT=claude LINK_REPO=''
printf 'REPO=o/board\n' >"$T/board.env"
DUE=$(( $(date +%s) + 3600 ))
printf '5\t%s\tcard\n' "$DUE" >"$T/qa.tsv"
ASK='How to test #N: open the app. <!-- ask: ok|problem -->'
"$S" say '#5' "${ASK/N/5}" >"$T/o0" 2>&1
chk "watched card: test steps posted" '[ $? -eq 0 ]'
: >"$T/board.log"
printf 'Still waiting for your check.\n' >"$T/note"
T0=$(date +%s)
"$D/tools/board" qa-note 5 -F "$T/note" >"$T/o1" 2>&1
rc=$?; cat "$T/o1"
chk "qa-note posted" '[ $rc -eq 0 ]'
chk "due unchanged" \
  'grep -qx "$(printf "5\t%s\tcard" "$DUE")" "$T/qa.tsv"'
chk "notes row has the new time" \
  'awk -v t="$T0" "\$1==5 && \$2>=t" "$T/qa.tsv.notes" | grep -q .'
chk "no board verify or move: stays in Verify" '[ ! -s "$T/board.log" ]'
"$S" say '#6' "${ASK/N/6}" >"$T/o2" 2>&1
chk "no row: say runs board verify as today" \
  'grep -q "^verify 6 --no-test " "$T/board.log"'
echo "passed $P, failed $F"; [ $F = 0 ]
