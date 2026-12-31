#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4650: a refusal shows the passing form, every reason on its own
# line, and the log counts refusals before a pass.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR/kept-output"
printf '#!/bin/bash\necho "claim one unclear"\necho "claim two says no"\nexit 1\n' >"$T/hook"; chmod +x "$T/hook"
export CLAIM_GATE_HOOK=$T/hook
G=$ROOT/tools/claim-gate
POST='The fix is done. It was rewritten and it works. All checks pass.
Evidence: tests/test_claim_gate.sh:1'
out=$(printf '%s\n' "$POST" | "$G" w 2>&1); rc=$?
check "refused (exit 2)" "[ $rc -eq 2 ]"
check "example shows (evidence 1) and (evidence 2)" "echo \"\$out\" | grep -q '(evidence 1)' && echo \"\$out\" | grep -q '(evidence 2)'"
check "example names lesson 3944" "echo \"\$out\" | grep -q 'lesson 3944'"
check "reason one on its own line" "echo \"\$out\" | grep -q 'claim one unclear'"
check "reason two on its own line" "echo \"\$out\" | grep -q 'claim two says no'"
check "unclear hint names keep-output" "echo \"\$out\" | grep -q 'tools/keep-output'"
LONG=$(printf 'word%.0s ' $(seq 1 200))
printf '#!/bin/bash\necho "%s"\necho tailreason\nexit 1\n' "$LONG" >"$T/hook"
out=$(printf '%s\n' "$POST" | "$G" w 2>&1)
check "long line cut on its own, later reason kept" "echo \"\$out\" | grep -q tailreason && echo \"\$out\" | grep -q '\.\.\.\$'"
printf '#!/bin/bash\nexit 0\n' >"$T/hook"
out=$(printf '%s\n' "$POST" | "$G" w 2>&1); rc=$?
check "passes" "[ $rc -eq 0 ]"
check "log: passed after 2 refusals" "grep passed \"\$STATE_DIR/claim-gate.log\" | grep -q '\"after_refusals\": 2'"
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
