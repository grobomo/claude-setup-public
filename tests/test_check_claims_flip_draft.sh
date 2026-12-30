#!/usr/bin/env bash
# Tests #4252: the flipping draft gets the same verdict in 5 runs. LIST
# words the claim differently each run (odd/even); the judge must see
# the reply's own line, not that wording. A flaky verdict call is
# outvoted (majority of up to 3).
# Usage: bash tests/test_check_claims_flip_draft.sh
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export CHECK_CLAIMS_STATE=$T/st CHECK_CLAIMS_TIMEOUT=4 PAIN_CMD=true
export CHECK_CLAIMS_MODEL="python3 -I $T/fake.py"
export T
cat > "$T/fake.py" <<'PY'
import json, os, sys
T = os.environ["T"]
def bump(name):
    p = os.path.join(T, name)
    n = int(open(p).read()) if os.path.exists(p) else 0
    open(p, "w").write(str(n + 1))
    return n
s = sys.stdin.read()
if "list the factual claims" in s:
    w = "odd" if bump("list") % 2 == 0 else "even"
    line = [l for l in s.splitlines() if "(evidence" in l][0]
    print(json.dumps({"claims": [{"claim": "wording-" + w, "quote": line,
                                  "evidence": None}]}))
    sys.exit(0)
if os.path.exists(os.path.join(T, "seq")):  # flaky verdict mode
    seq = open(os.path.join(T, "seq")).read().split()
    print(json.dumps({"verdict": seq[bump("v") % len(seq)]}))
    sys.exit(0)
claim = [l for l in s.splitlines() if l.startswith("CLAIM:")][0]
print(json.dumps({"verdict": "no" if "odd" in claim else "yes"}))
PY
cp "$ROOT/tests/fixtures/check-claims-flip/draft.txt" "$T/reply"
cd "$ROOT" || exit 1
cc() { rm -rf "$T/st"; python3 -I tools/check-claims "$T/reply" >/dev/null 2>&1; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
rcs=""
for i in 1 2 3 4 5; do cc; rcs="$rcs $?"; done
check "5 runs, wording flips each run: same verdict ($rcs )" '[ "$(echo $rcs | tr " " "\n" | sort -u | wc -l)" = 1 ]'
check "that verdict is allow" '[ "${rcs# }" = "0 0 0 0 0" ]'
# flaky verdict calls: majority of 3 decides
echo "no yes no" > "$T/seq"; rm -f "$T/v"; cc; r1=$?
echo "yes no yes" > "$T/seq"; rm -f "$T/v"; cc; r2=$?
check "no,yes,no refused (1); yes,no,yes allowed (0): got $r1 $r2" '[ "$r1" = 1 ] && [ "$r2" = 0 ]'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
