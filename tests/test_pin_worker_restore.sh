#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# RCA 0057 option A: pin-worker keeps the pin it replaces; --clear restores it.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T PIN_LABEL_CMD=true REPO=
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1 (out: $OUT)"; F=$((F+1)); fi; }
pw() { OUT=$("$D/tools/pin-worker" "$@" 2>&1); }
pw claude6 1199
pw claude6 4079
chk "pin over a different card replaces it" '[ "$(cat $T/PIN/claude6)" = 4079 ]'
chk "old pin saved outside PIN/" '[ "$(cat $T/PIN-SAVED/claude6)" = 1199 ] && [ ! -e $T/PIN/PIN-SAVED ]'
chk "log names old and new" 'grep -q "claude6 pinned to #4079 (was #1199, new #4079)" $T/claude-work.log'
pw --clear claude6
chk "clear prints restore line" '[ "$OUT" = "claude6: restored pin #1199" ]'
chk "clear restores the file" '[ "$(cat $T/PIN/claude6)" = 1199 ] && [ ! -e $T/PIN-SAVED/claude6 ]'
chk "clear logs both cards" 'grep -q "claude6 pin #4079 cleared, restored pin #1199" $T/claude-work.log'
pw claude6 1199
chk "same card keeps nothing saved" '[ ! -e $T/PIN-SAVED/claude6 ]'
pw --clear claude6
chk "clear with nothing saved unpins" '[ ! -e $T/PIN/claude6 ] && [ "$OUT" = "claude6: unpinned" ]'
pw claude6 1199; pw claude6 4079; pw claude5 55; pw claude5 56
pw --clear --drop
chk "drop removes all pins and saved" '[ -z "$(find $T/PIN $T/PIN-SAVED -type f)" ] && [ "$OUT" = "all pins dropped" ]'
pw --clear claude6
chk "after drop nothing is restored" '[ ! -e $T/PIN/claude6 ]'
echo "passed $P failed $F"; [ $F -eq 0 ]
