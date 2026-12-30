#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# RCA 0057 option A: assign-worker keeps the assignment it replaces; --clear restores it.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T ASSIGN_LABEL_CMD=true REPO=
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1 (out: $OUT)"; F=$((F+1)); fi; }
pw() { OUT=$("$D/tools/assign-worker" "$@" 2>&1); }
pw claude6 1199
pw claude6 4079
chk "assign over a different card replaces it" '[ "$(cat $T/ASSIGN/claude6)" = 4079 ]'
chk "old card saved outside ASSIGN/" '[ "$(cat $T/ASSIGN-SAVED/claude6)" = 1199 ] && [ ! -e $T/ASSIGN/ASSIGN-SAVED ]'
chk "log names old and new" 'grep -q "claude6 assigned to #4079 (was #1199, new #4079)" $T/claude-work.log'
pw --clear claude6
chk "clear prints restore line" '[ "$OUT" = "claude6: restored, assigned to #1199" ]'
chk "clear restores the file" '[ "$(cat $T/ASSIGN/claude6)" = 1199 ] && [ ! -e $T/ASSIGN-SAVED/claude6 ]'
chk "clear logs both cards" 'grep -q "claude6 #4079 cleared, restored #1199" $T/claude-work.log'
pw claude6 1199
chk "same card keeps nothing saved" '[ ! -e $T/ASSIGN-SAVED/claude6 ]'
pw --clear claude6
chk "clear with nothing saved unassigns" '[ ! -e $T/ASSIGN/claude6 ] && [ "$OUT" = "claude6: unassigned" ]'
pw claude6 1199; pw claude6 4079; pw claude5 55; pw claude5 56
pw --clear --drop
chk "drop removes all assignments and saved" '[ -z "$(find $T/ASSIGN $T/ASSIGN-SAVED -type f)" ] && [ "$OUT" = "all assignments dropped" ]'
pw --clear claude6
chk "after drop nothing is restored" '[ ! -e $T/ASSIGN/claude6 ]'
echo "passed $P failed $F"; [ $F -eq 0 ]
