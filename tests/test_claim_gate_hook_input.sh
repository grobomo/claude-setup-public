#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4462: the model hook gets the same stripped text the rule checks judge:
# no test steps, no ask comment; the Done: line and the Evidence part stay.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      got: $(cat "$T/seen" 2>/dev/null)"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR"
printf '#!/bin/bash\ncp "$1" "%s/seen"\nexit 0\n' "$T" >"$T/hook"; chmod +x "$T/hook"
export CLAIM_GATE_HOOK=$T/hook
printf '#!/bin/bash\nexit 0\n' >"$T/gh"; chmod +x "$T/gh"; export GH=$T/gh
SHA=o/r#5
run() { rm -f "$T/seen"; printf '%s\n' "$1" | "$ROOT/tools/claim-gate" t >/dev/null 2>&1; }

# (a) board verify shape: Done line, blank, steps (with ask comment), Evidence
run "Done: the gate is fixed and merged.

How to test #5:
1. Open the app and see it works.
2. Tap the card; it passes.

Tap ok if it works, problem if not. <!-- ask:ok|problem -->

Evidence: $SHA"
check "a: steps and comment absent" "[ -f $T/seen ] && ! grep -qi 'how to test\|Open the app\|Tap ok\|ask:' $T/seen"
check "a: Done line and Evidence present" "grep -q 'Done: the gate is fixed' $T/seen && grep -q 'Evidence: $SHA' $T/seen"
# (b) Evidence after the steps, no blank line, still present
run "The bug is fixed.
## How to test
1. See that it works.
Evidence: $SHA"
check "b: Evidence after steps kept" "grep -q 'Evidence: $SHA' $T/seen && ! grep -q 'See that it works' $T/seen"
# (c) no steps: same text as the post
run "The bug is fixed.
Evidence: $SHA"
check "c: no steps, same claims" "[ \"\$(cat $T/seen)\" = \"\$(printf 'The bug is fixed.\nEvidence: %s' $SHA)\" ]"
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
