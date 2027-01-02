#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #1675: `board block N WHY` posts only a reason unblock-cards can read
# (#N or PR N); bare digits are rewritten; --manual allows none.
# Fake gh and secretary; the snapshot goes to a temp file.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin"
printf '#!/bin/sh\necho "$*" >>"%s/gh.log"\n' "$T" >"$T/bin/gh"
# secretary say REF -F FILE: log the posted text
printf '#!/bin/sh\ncat "$4" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
chmod +x "$T/bin/"*
export GH=$T/bin/gh SECRETARY=$T/bin/secretary BOARD_SNAPSHOT=$T/snap
printf "REPO=o/board\nPUBLIC_REPO=o/code\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env
BOARD=${BOARD:-$D/tools/board}
go() { rm -f "$T/gh.log" "$T/say.log"; OUT=$("$BOARD" block "$@" 2>&1); RC=$?; }
posted() { cat "$T/say.log" 2>/dev/null; }
labels() { grep -c -- "--add-label blocked" "$T/gh.log" 2>/dev/null || echo 0; }
# what unblock-cards sees in a posted note
seen() { python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); from block_refs import refs; print(refs(sys.stdin.read()))' "$D/tools"; }

go 5 "1666"
t "B1 bare 1666 -> Blocked: waits on #1666, label added" '[ $RC = 0 ] && [ "$(posted)" = "Blocked: waits on #1666" ] && [ "$(labels)" = 1 ]'
go 5 "1661, 1666"
t "B2 bare list -> each gets a #" '[ "$(posted)" = "Blocked: waits on #1661, #1666" ]'
go 5 "waits on PR 12"
t "B3 waits on PR 12 ok, unchanged" '[ $RC = 0 ] && [ "$(posted)" = "Blocked: waits on PR 12" ]'
go 5 "After: #3, PR 44"
t "B4 #N form ok" '[ $RC = 0 ] && [ "$(posted)" = "Blocked: After: #3, PR 44" ]'
go 5 "the user"
t "B5 no ref -> rc 2, nothing posted, no label" '[ $RC = 2 ] && [ ! -e "$T/say.log" ] && [ "$(labels)" = 0 ] && [[ $OUT == *"waits on #M"* ]]'
go 5 "the user" --manual
t "B6 --manual allows no ref, note says (manual unblock)" '[ $RC = 0 ] && [ "$(posted)" = "Blocked: the user (manual unblock)" ]'
go 5 --manual "the user"
t "B7 --manual before WHY too" '[ $RC = 0 ] && [ "$(labels)" = 1 ]'
go 5 ""
t "B8 empty reason -> rc 2" '[ $RC = 2 ]'
go 5 "waits on PR 12" --manual
t "B9 --manual with a ref keeps the plain note" '[ "$(posted)" = "Blocked: waits on PR 12" ]'
for w in 1666 "1661 1666" "waits on PR 12" "x #7"; do
  go 5 "$w"; n=$(posted | seen)
  t "B10 unblock-cards refs() finds the blocker in '$w'" '[ "$n" != "([], [])" ]'
done
go 5 "the user" --manual
t "B11 manual note has no ref (stays until a human lifts it)" '[ "$(posted | seen)" = "([], [])" ]'
# #2225: an Evidence:/Sources: section is kept on its own lines
go 5 $'waits on PR 1: x\n  (evidence 1).\n\nEvidence:\n1. /a/b.txt'
t "B12 Evidence section kept, reason still one line" '[ $RC = 0 ] && [ "$(posted)" = $'"'"'Blocked: waits on PR 1: x (evidence 1).\n\nEvidence:\n1. /a/b.txt'"'"' ]'
go 5 $'the user\nSources:\n- o/r#99'
t "B13 ref only in Sources -> rc 2, nothing posted" '[ $RC = 2 ] && [ ! -e "$T/say.log" ]'
go 5 $'1666\nEvidence: x'
t "B14 bare digits before Evidence still rewritten" '[ "$(posted)" = $'"'"'Blocked: waits on #1666\n\nEvidence: x'"'"' ]'
# #4948: a wait on a delegate key open in delegate.jsonl
mkdir -p "$T/st"; export STATE_DIR=$T/st
printf '{"key":"dl-aaaaaaaa","t":1,"text":"x"}\n{"key":"dl-bbbbbbbb","t":1,"text":"y"}\n{"key":"dl-bbbbbbbb","t":2,"done":true}\n' >"$T/st/delegate.jsonl"
go 5 "waits on dl-aaaaaaaa"
t "B15 open key accepted, label added" '[ $RC = 0 ] && [ "$(posted)" = "Blocked: waits on dl-aaaaaaaa" ] && [ "$(labels)" = 1 ]'
go 5 "waits on dl-cccccccc"
t "B16 unknown key refused, nothing posted" '[ $RC = 2 ] && [ ! -e "$T/say.log" ] && [ "$(labels)" = 0 ]'
go 5 "waits on dl-aaaaaaaa and dl-cccccccc"
t "B17 one unknown key among two refused" '[ $RC = 2 ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
