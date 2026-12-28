#!/bin/bash
# #1728, card NT: words after an evidence entry get one clear reason.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR"
export CLAIM_GATE_HOOK=$T/no-such-hook
G=$ROOT/tools/claim-gate
K=$("$ROOT/tools/keep-output" echo hi 2>/dev/null)
out=$(printf 'Fixed.\nEvidence:\n1. %s (holds the feed file)\n' "$K" | "$G" t 2>&1); rc=$?
check "words after a path: one reason naming it" "[ $rc -eq 2 ] && [ \$(echo \"\$out\" | grep -c 'drop the words after') -eq 1 ] && echo \"\$out\" | grep -qF \"$K: drop the words after $K\" && ! echo \"\$out\" | grep -q 'not a URL'"
out=$(printf 'Fixed.\nEvidence: %s\n' "$K" | "$G" t 2>&1)
check "bare path passes" "[ \$? -eq 0 ]"
out=$(printf 'Fixed.\nEvidence: stray\n' | "$G" t 2>&1)
check "lone stray word keeps the generic reason" "echo \"\$out\" | grep -q 'stray: not a URL'"
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
