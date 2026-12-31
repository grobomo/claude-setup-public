#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for delegate --done KEY --why TEXT (#4626): retire the open card.
# Run: bash tests/test_delegate_done_card.sh [DELEGATE]
cd "$(dirname "$0")/.." || exit 1
X=$(realpath "${1:-tools/delegate}")
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
K=dl-0123abcd
cat >"$D/board" <<'S'
#!/bin/bash
echo "$*" >>"$STUB_LOG"
if [ "$2" = 77 ]; then echo "board: #77 has a comment from a person (x): not dropped" >&2; exit 3; fi
touch "$STUB_OPEN.dropped"; exit 0
S
cat >"$D/find" <<'S'
#!/bin/bash
[ "$1" = dl-0123abcd ] || exit 0
[ -e "$STUB_OPEN.dropped" ] || echo 55
[ -n "$WITH77" ] && echo 77
exit 0
S
chmod +x "$D/board" "$D/find"
export DELEGATE_BOARD=$D/board DELEGATE_FIND_CARD=$D/find STUB_LOG=$D/log STUB_OPEN=$D/open
: >"$D/log"
out=$("$X" --done $K --why "job given up"); rc=$?
t "retire rc 0 ($rc)" [ "$rc" = 0 ]
t "row appended" grep -q '"done": true' "$STATE_DIR/delegate.jsonl"
t "drop called once with reason" [ "$(cat "$D/log")" = "drop 55 retired: job given up" ]
t "prints dropped" grep -q "^dropped #55" <<<"$out"
out=$("$X" --done $K --why "job given up")
t "second call drops nothing" [ "$(wc -l <"$D/log")" = 1 ]
t "second call says no open card" grep -q "^no open card" <<<"$out"
: >"$D/log"
out=$("$X" --done dl-ffffffff --why "x y z")
t "other key: no board call" [ ! -s "$D/log" ]
t "other key: no open card" grep -q "no open card" <<<"$out"
out=$("$X" --done $K); rc=$?
t "without --why rc 0 ($rc)" [ "$rc" = 0 ]
t "without --why no board call" [ ! -s "$D/log" ]
rm -f "$D/open.dropped"
: >"$D/log"
out=$(WITH77=1 "$X" --done $K --why "no longer needed")
t "refusal prints board reason" grep -q "refused #77: board: #77 has a comment from a person" <<<"$out"
t "refusal does not stop the other drop" grep -q "^dropped #55" <<<"$out"
"$X" --done $K --why "  " 2>/dev/null; rc=$?
t "empty --why rc 2 ($rc)" [ "$rc" = 2 ]
"$X" "some text here" --why x 2>/dev/null; rc=$?
t "--why without --done rc 2 ($rc)" [ "$rc" = 2 ]
exit $fail
