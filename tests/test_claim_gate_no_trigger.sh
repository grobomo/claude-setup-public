#!/bin/bash
# #2707: Evidence entries are checked even with no trigger word.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR/kept-output"
# a hook that fails if it is ever run
printf '#!/bin/bash\ntouch %s/hook-ran\nexit 1\n' "$T" >"$T/hook"; chmod +x "$T/hook"
export CLAIM_GATE_HOOK=$T/hook
G=$ROOT/tools/claim-gate
gate() { printf '%s\n' "$2" | "$G" "$1" 2>&1; }
SHA=$(git -C "$ROOT" rev-parse HEAD)

out=$(gate t "Just a note.
Evidence: $STATE_DIR/kept-output/gone.txt")
check "no trigger, missing kept file: refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'saved output file missing'"
out=$(gate t "Just a note.
Evidence: $SHA")
check "no trigger, good entry: allowed" "[ \$? -eq 0 ]"
check "no trigger, good entry: hook not run" "[ ! -e $T/hook-ran ]"
out=$(gate t "Just a note.")
check "no trigger, no entries: allowed" "[ \$? -eq 0 ]"
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
