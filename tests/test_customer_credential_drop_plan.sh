#!/usr/bin/env bash
# Tests for #3616: the customer credential drop plan and its record.
# Usage: bash tests/test_customer_credential_drop_plan.sh
# PLAN / REC / PARENT may be set to test a copy (the mutation checks do).
# shellcheck disable=SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PLAN=${PLAN:-$ROOT/wiki/plans/customer-credential-drop.md}
REC=${REC:-$ROOT/wiki/decisions/0251-customer-credential-drop.md}
PARENT=${PARENT:-$ROOT/wiki/plans/new-customer-deploy.md}
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1))
  else echo "FAIL  $1"; fail=$((fail+1)); fi; }

for part in "Threat model" "Options" "Choice" "Customer steps" "Runner side" "Deletion" "Open"; do
  check "part: $part" "grep -q '^## $part\$' \"\$PLAN\""
done
check "plan has an Index line near the top" "head -3 \"\$PLAN\" | grep -q '^<!-- Index: '"
check "record has an Index line and a Topics line" \
  "head -4 \"\$REC\" | grep -q '^<!-- Index: ' && head -4 \"\$REC\" | grep -q '^Topics: '"
check "record has Status: proposed" "grep -q '^Status: proposed' \"\$REC\""
check "record cites 0109 line 19" "grep -q 'wiki/decisions/0109-provider-console-access.md:19' \"\$REC\""
check "parent plan credential line links the plan" \
  "grep 'Customer credential path' \"\$PARENT\" | grep -q 'customer-credential-drop.md'"
check "Options names two tools" "grep -q 'GnuPG' \"\$PLAN\" && grep -q 'age' \"\$PLAN\""
check "Reddit line present" "grep -q 'Reddit' \"\$PLAN\""

# code blocks in the plan: every line at most 38 columns
long=$(awk '/^```/{b=!b; next} b && length($0)>38 {print length($0)": "$0}' "$PLAN")
check "code blocks at most 38 columns" '[ -z "$long" ]'
check "plan has code blocks" "[ \$(grep -c '^\`\`\`\$' \"\$PLAN\") -ge 10 ]"
# each numbered customer step 1-5 has a Check and an Undo line
steps=$(awk '/^## Customer steps/{s=1;next} /^## /{s=0} s' "$PLAN")
check "5 Check lines and 5 Undo lines in Customer steps" \
  '[ "$(grep -c "^Check:" <<<"$steps")" -ge 5 ] && [ "$(grep -c "^Undo:" <<<"$steps")" -ge 5 ]'
check "ASCII only" "! LC_ALL=C grep -q -P '[^\\x00-\\x7F]' \"\$PLAN\" \"\$REC\""

if [ -z "${CCD_INNER:-}" ]; then
# mutations: a copy that breaks a rule must fail this test
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
sed 's/^## Deletion$/## Removal/' "$PLAN" >"$T/p1.md"
out=$(PLAN=$T/p1.md CCD_INNER=1 bash "$0" 2>&1 | grep -c '^FAIL  part: Deletion'); 
check "copy with no Deletion part fails" '[ "$out" = 1 ]'
sed 's/^gpg --import drop-key.asc$/gpg --import drop-key.asc --no-tty --quiet --batch/' "$PLAN" >"$T/p2.md"
out=$(PLAN=$T/p2.md CCD_INNER=1 bash "$0" 2>&1 | grep -c '^FAIL  code blocks')
check "copy with a 40-column command fails" '[ "$out" = 1 ]'
sed 's/^Status: proposed.*/Status: accepted/' "$REC" >"$T/r.md"
out=$(REC=$T/r.md CCD_INNER=1 bash "$0" 2>&1 | grep -c '^FAIL  record has Status')
check "copy with another Status fails" '[ "$out" = 1 ]'

fi
echo "pass=$pass fail=$fail"; [ "$fail" -eq 0 ]
