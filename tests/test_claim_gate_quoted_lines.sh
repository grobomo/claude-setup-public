#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4581: a line quoted with '> ' (the user's chat) is not a claim of ours.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR/kept-output"
printf '#!/bin/bash\nexit 1\n' >"$T/hook"; chmod +x "$T/hook"
export CLAIM_GATE_HOOK=$T/hook
G=$ROOT/tools/claim-gate
gate() { printf '%s\n' "$2" | "$G" "$1" 2>&1; }

out=$(gate t "User said:
> the fix is done and all tests pass")
check "quoted result words: allowed" "[ \$? -eq 0 ]"
out=$(gate t "User said:
the fix is done and all tests pass")
check "same line unquoted: refused" "[ \$? -eq 2 ]"
out=$(gate t "> quoted note
The fix is done and all tests pass")
check "claim next to a quote: refused" "[ \$? -eq 2 ]"
out=$(gate t "a > b is done and tests pass")
check "'>' inside a line is not a quote: refused" "[ \$? -eq 2 ]"
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
