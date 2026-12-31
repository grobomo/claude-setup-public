#!/usr/bin/env bash
# shellcheck disable=SC2034  # rc is read by eval in check
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4632: a pure-quote line (or says span) with a valid (evidence N)
# tag whose quote is not in entry N is refused in code, no model call.
# Usage: bash tests/test_check_claims_tagged_quote.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
RIGHT="tests/.cctq-right.$$.tmp"; OTHER="tests/.cctq-other.$$.tmp"
trap 'rm -rf "$T" "$ROOT/$RIGHT" "$ROOT/$OTHER"' EXIT INT TERM
export CHECK_CLAIMS_STATE=$T/st CHECK_CLAIMS_TIMEOUT=4 PAIN_CMD=true
export CHECK_CLAIMS_MODEL="python3 -I $T/fake.py" CALLS=$T/calls
cat > "$T/fake.py" <<'PY'
import json, os, sys
s = sys.stdin.read()
open(os.environ["CALLS"], "a").write("x\n")
if "list the factual claims" in s:
    print(json.dumps({"claims": [{"claim": "the run was green",
        "quote": "the run was green", "evidence": os.environ["REL"]}]}))
    sys.exit(0)
print(json.dumps({"verdict": "yes"}))
PY
export REL=$RIGHT
echo "claude1 completed 3 cards this week, none reopened" > "$ROOT/$RIGHT"
printf '%s\n' "an unrelated kept file" "line 2 of it has other words" > "$ROOT/$OTHER"
cc() { : > "$CALLS"; (cd "$ROOT" && python3 -I tools/check-claims "$T/reply" 2>"$T/err"); }
calls() { wc -l < "$CALLS"; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (err: $(cat "$T/err"))"; fail=$((fail+1)); fi; }
Q='- "claude1 completed 3 cards this week, none reopened" (evidence 1)'
printf '%s\n' "$Q" "Evidence: $RIGHT" > "$T/reply"
cc; check "right file: allow" '[ $? -eq 0 ]'
printf '%s\n' "$Q" "Evidence: $OTHER" > "$T/reply"
cc; rc=$?
check "wrong file: refused" '[ $rc -eq 1 ]'
check "wrong file: reason names the entry" 'grep -q "quote not in evidence 1: claude1 completed" "$T/err"'
check "wrong file: no model call" '[ "$(calls)" -eq 0 ]'
# says span: text nowhere in the entry
S="$OTHER:2"
printf '%s\n' "- \`$S\` says: \"line 2 of it has other words\" (evidence 1)" "Evidence: $S" > "$T/reply"
cc; check "says span in its row: no refusal reason" '! grep -q "quote not in evidence" "$T/err"'
printf '%s\n' "- \`$S\` says: \"this sentence is nowhere in it\" (evidence 1)" "Evidence: $S" > "$T/reply"
cc; rc=$?
check "says span text not in entry: refused" '[ $rc -eq 1 ] && grep -q "quote not in evidence 1: this sentence" "$T/err"'
check "says span: no model call" '[ "$(calls)" -eq 0 ]'
# untagged prose still goes to the model
printf '%s\n' "The run was green." "Evidence: $OTHER" > "$T/reply"
cc; check "untagged prose: model called" '[ "$(calls)" -ge 1 ]'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
