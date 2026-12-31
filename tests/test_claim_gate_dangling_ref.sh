#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4673: an "(evidence N)" ref needs a non-blank entry N.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR/kept-output"
printf '#!/bin/bash\nexit 0\n' >"$T/hook"; chmod +x "$T/hook"
export CLAIM_GATE_HOOK=$T/hook
G=$ROOT/tools/claim-gate
gate() { printf '%s\n' "$2" | "$G" "$1" 2>&1; }
SHA=$(git -C "$ROOT" rev-parse HEAD)

out=$(gate t "\"the line\" (evidence 1)
Evidence:
1. ")
check "blank entry 1: refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'entry 1 is blank'"
out=$(gate t "\"the line\" (evidence 1)
Evidence:
1. $SHA")
check "entry 1 filled: allowed" "[ \$? -eq 0 ]"
out=$(gate t "Just a note (evidence 2)
Evidence:
1. $SHA")
check "no trigger, ref 2 missing: refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'points to no entry 2'"
out=$(gate t "Just a note (evidence 1)")
check "ref with no Evidence part: refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'points to no entry 1'"
out=$(gate t "Just a note (evidence 1)
Evidence: $SHA")
check "unnumbered entry counts as 1: allowed" "[ \$? -eq 0 ]"
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
