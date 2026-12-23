#!/usr/bin/env bash
# Tests #2252: a pure-quote line proven in code passes even when the
# extractor rewords it; a quote not in entry N still fails.
# Usage: bash tests/test_check_claims_prepass.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
EV="$ROOT/tests/.ccp-ev.$$.tmp"
trap 'rm -rf "$T" "$EV"' EXIT INT TERM
export CHECK_CLAIMS_STATE=$T/st CHECK_CLAIMS_TIMEOUT=4 PAIN_CMD=true
export CHECK_CLAIMS_MODEL="python3 -I $T/fake.py"
cat > "$T/fake.py" <<'PY'
import json, os, sys
s = sys.stdin.read()
if "list the factual claims" in s:
    # rewords every quoted line: its quote is not in the reply
    q = [l for l in s.splitlines() if l.startswith('- "')]
    print(json.dumps({"claims": [{"claim": "x", "quote": ("reworded " if os.environ.get("REWORD") else "") + l,
        "evidence": "%s"} for l in q]}).replace("%s", os.environ["REL"]))
    sys.exit(0)
print(json.dumps({"verdict": "no"}))
PY
REL=${EV#"$ROOT/"}; export REL
echo "claude1 completed 3 cards this week, none reopened" > "$EV"
cc() { REWORD=${REWORD-} python3 -I "$ROOT/tools/check-claims" "$T/reply" 2>"$T/err"; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (err: $(cat "$T/err"))"; fail=$((fail+1)); fi; }
printf '%s\n' '- "claude1 completed 3 cards this week, none reopened" (evidence 1)' "Evidence: $REL" > "$T/reply"
REWORD=1; export REWORD
cc; check "quote in entry 1, extractor rewords: allow" '[ $? -eq 0 ]'
check "counted as verbatim" 'tail -1 "$T/st/flow-claims.jsonl" | grep -q "\"verbatim\": 1"'
unset REWORD
printf '%s\n' '- "claude9 completed 3 cards this week, none reopened" (evidence 1)' "Evidence: $REL" > "$T/reply"
cc; check "quote not in entry 1: refused" '[ $? -eq 1 ]'
printf '%s\n' '- "claude1 completed 3 cards this week, none reopened" (evidence 2)' 'Evidence:' "1. tools/doing" "2. $REL" > "$T/reply"
REWORD=1; export REWORD
cc; check "numbered list, quote in entry 2: allow" '[ $? -eq 0 ]'
check "numbered list: counted verbatim" 'tail -1 "$T/st/flow-claims.jsonl" | grep -q "\"verbatim\": 1"'
unset REWORD
# shellcheck disable=SC2034  # used by eval in check
V='tail -1 "$T/st/flow-claims.jsonl" | grep -q "\"verbatim\": 1"'
Q='- "claude1 completed 3 cards this week, none reopened" (evidence 2)'
REWORD=1; export REWORD
printf '%s\n' "$Q" 'Evidence:' '' "1. tools/doing" "2. $REL" > "$T/reply"
cc; check "blank line then list: entries read" '[ $? -eq 0 ] && eval "$V"'
printf '%s\n' "$Q" 'Evidence:' '' '' "1. tools/doing" "2. $REL" > "$T/reply"
cc; check "two blank lines then list: entries read" '[ $? -eq 0 ] && eval "$V"'
printf '%s\n' "$Q" 'Evidence:' 'see below' "1. tools/doing" "2. $REL" > "$T/reply"
cc; check "text line between: list not read" '[ $? -eq 0 ] && ! eval "$V"'
unset REWORD
# #2468: a short quote equal to a whole line passes the prepass
printf '%s\n' "passed 25, failed 0" "x passed 25, failed 0 y" > "$EV"
REWORD=1; export REWORD
printf '%s\n' '- "passed 25, failed 0" (evidence 1)' "Evidence: $REL" > "$T/reply"
cc; check "short whole-line quote, reworded: allow" '[ $? -eq 0 ]'
printf '%s\n' "x passed 25, failed 0 y" > "$EV"
unset REWORD
cc; check "short quote that is part of a line: refused" '[ $? -eq 1 ]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
