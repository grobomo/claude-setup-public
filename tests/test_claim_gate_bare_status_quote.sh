#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4828: a bare quote of a short whole kept line ("MERGED") and
# "PR N is merged" against a kept gh pr view output pass without the
# judge; a quote or PR number not in the file still fails. The
# verdict stub always answers "no", so only the code can pass them.
# Usage: bash tests/test_claim_gate_bare_status_quote.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export CHECK_CLAIMS_STATE=$T/st CHECK_CLAIMS_TIMEOUT=4
export PAIN_CMD=true LIST_FILE=$T/list.json
export CHECK_CLAIMS_MODEL="python3 -I $T/fake.py"
cat > "$T/fake.py" <<'PY'
import json, os, sys
s = sys.stdin.read()
if "list the factual claims" in s:
    print(open(os.environ["LIST_FILE"]).read()); sys.exit(0)
open(os.environ["LIST_FILE"] + ".v", "a").write("x\n")
print(json.dumps({"verdict": "no"}))
PY
K=$T/st/kept-output
mkdir -p "$K"
KF=$K/20261231-234200-abc.txt
printf '%s\n' '$ gh pr view 4221 --json state -q .state' \
  MERGED 'exit: 0' > "$KF"
# mk QUOTE CLAIM LINE...: reply = lines, blank, Evidence: $KF
mk() {
  q=$1 c=$2; shift 2
  { printf '%s\n' "$@"; printf '\nEvidence: %s\n' "$KF"; } > "$T/reply"
  python3 -I -c 'import json,sys; print(json.dumps({"claims":
    [{"claim": sys.argv[2], "quote": sys.argv[1],
      "evidence": sys.argv[3]}]}))' "$q" "$c" "$KF" > "$LIST_FILE"
  rm -f "$LIST_FILE.v"
}
cc() { python3 -I "$ROOT/tools/check-claims" "$T/reply" 2>"$T/err"; }
nv() { cat "$LIST_FILE.v" 2>/dev/null | wc -l; }
pass=0; fail=0
ok() {
  if eval "$2"; then echo "PASS  $1"; pass=$((pass+1))
  else echo "FAIL  $1 ($(head -c 300 "$T/err"))"; fail=$((fail+1)); fi
}
# 23:42: the bare quote "MERGED" of a whole kept line
mk MERGED "Status is MERGED" '"MERGED"'
cc; r=$?
ok "bare quote MERGED of a kept line: allow" '[ $r -eq 0 ]'
ok "bare quote: no judge call" '[ "$(nv)" -eq 0 ]'
# 22:13: "PR 4221 is merged" against the kept gh pr view output
mk "PR 4221 is merged" "PR 4221 is merged" 'PR 4221 is merged.'
cc; r=$?
ok "PR 4221 is merged, kept MERGED: allow" '[ $r -eq 0 ]'
ok "PR line: no judge call" '[ "$(nv)" -eq 0 ]'
# negatives
mk CLOSED "Status is CLOSED" '"CLOSED"'
cc; r=$?
ok "quote absent from the file: refuse" '[ $r -ne 0 ]'
mk "PR 4222 is merged" "PR 4222 is merged" 'PR 4222 is merged.'
cc; r=$?
ok "other PR number: refuse" '[ $r -ne 0 ]'
mk "MERGED" "Status is MERGED" 'Status is MERGED'
cc; r=$?
ok "unquoted short restatement: judged, refuse" '[ $r -ne 0 ]'
printf '%s\n' '$ gh pr view 4221 --json state -q .state' \
  MERGED 'exit: 1' > "$KF"
mk "PR 4221 is merged" "PR 4221 is merged" 'PR 4221 is merged.'
cc; r=$?
ok "kept command failed (exit 1): refuse" '[ $r -ne 0 ]'
echo "passed $pass, failed $fail (last rc $r)"
[ "$fail" -eq 0 ]
