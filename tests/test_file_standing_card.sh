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
export ROUTE_BOARD_CMD=$T/board STANDING_NOW=1000000
r() { OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; LOG=$(cat "$T/log" 2>/dev/null); }
: >"$T/log"
r
chk "F1 dry run names the first item, files nothing" '[[ $OUT == "would file aa"* ]] && [ ! -s "$T/log" ] && [ ! -e "$T/st.json" ]'
r --apply
chk "F2 apply files ONE card: Queued, worker-ok, Plan body" '[ "$(grep -c ^board "$T/log")" = 1 ] && [[ $LOG == *"[add] [Queued] [Job A] [Plan: do A more A] [--label] [worker-ok]"* ]]'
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
echo "passed $P failed $F"; [ "$F" = 0 ]
