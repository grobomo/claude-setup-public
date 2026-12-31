#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4586: per-caller pace in tools/gh_limit.py (run() and the shim).
# Stub gh, fixed clock (GH_LIMIT_NOW), GH_LIMIT_SLEEP_LOG: no real sleep.
# Usage: bash tests/test_gh_limit_pacing.sh
# shellcheck disable=SC2016,SC1091
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
printf '#!/bin/sh\nexit 0\n' > "$T/gh"
chmod +x "$T/gh"
export GH=$T/gh GH_LIMIT_NOW=1800000000
pass=0; fail=0
check() {
  if eval "$2"; then echo "PASS  $1"; pass=$((pass+1))
  else echo "FAIL  $1 (out: $out)"; fail=$((fail+1)); fi
}
# calls CALLER N: N run() calls in one process; prints rc counts
calls() {
  python3 -I - "$ROOT/tools" "$T/gh" "$1" "$2" <<'PY'
import collections, sys
sys.path.insert(0, sys.argv[1])
import gh_limit
c = collections.Counter(
    gh_limit.run([sys.argv[2], "pr", "list"], caller=sys.argv[3]).returncode
    for _ in range(int(sys.argv[4])))
print(" ".join(f"rc{k}={v}" for k, v in sorted(c.items())))
PY
}
fresh() { rm -rf "$T/s" "$T/sl"; export GH_LIMIT_DIR=$T/s GH_LIMIT_SLEEP_LOG=$T/sl; }
nsl() { wc -l < "$T/sl" 2>/dev/null || echo 0; }

# 1. 300 calls of one caller in one minute: 150 go at once, 150 wait
fresh
out=$(calls runaway 300)
check "300 calls all go out" '[ "$out" = "rc0=300" ]'
out=$(nsl)
check "150 of them paced (budget 150/min)" '[ "$out" = 150 ]'
out=$(tail -1 "$T/sl")
check "last wait is about a minute" '[ "$out" = 60.0 ]'
out=$(grep -c "	runaway	pr list	paced$" "$T/s/hits.tsv")
check "each paced call logged in hits.tsv" '[ "$out" = 150 ]'

# 2. a second caller in the same minute goes out with no wait
out=$(calls router 50); out="$out sleeps=$(nsl)"
check "other caller not slowed" '[ "$out" = "rc0=50 sleeps=150" ]'

# 3. over GH_LIMIT_MAX_SLEEP: refused with rc 75, no sleep
out=$(GH_LIMIT_MAX_SLEEP=30 calls runaway 5); out="$out sleeps=$(nsl)"
check "wait over cap -> rc 75" '[ "$out" = "rc75=5 sleeps=150" ]'

# 4. budget 0 paces nothing
fresh
out=$(GH_LIMIT_CALLER_PER_MIN=0 calls runaway 300); out="$out sleeps=$(nsl)"
check "budget 0: no pacing" '[ "$out" = "rc0=300 sleeps=0" ]'

# 5. refill: a minute later the bucket is full again
fresh
calls runaway 150 >/dev/null
out=$(GH_LIMIT_NOW=1800000060 calls runaway 150); out="$out sleeps=$(nsl)"
check "bucket refills after a minute" '[ "$out" = "rc0=150 sleeps=0" ]'

# 6. the shim paces too (caller from GH_CALLER)
fresh
mkdir -p "$T/bin"
for _ in 1 2 3; do
  GH_REAL=$T/gh GH_CALLER=shimmy GH_LIMIT_CALLER_PER_MIN=2 \
    "$ROOT/tools/gh-shim/gh" pr list
done
out=$(nsl)
check "shim paces its caller" '[ "$out" = 1 ]'

# 7. gh-limit-check: --top marks paced, plain check ignores paced rows
fresh
unset GH_LIMIT_NOW
mkdir -p "$T/s"
for _ in 1 2 3; do
  printf '%s\trunaway\tpr list\t-\t?\n' "$(date +%s)" >> "$T/s/calls.tsv"
  printf '%s\trunaway\tpr list\tpaced\n' "$(date +%s)" >> "$T/s/hits.tsv"
done
out=$(python3 -I "$ROOT/tools/gh-limit-check" --top)
check "--top marks the paced caller" 'echo "$out" | grep -q "runaway  pr list  paced 3"'
out=$(GH=/bin/false python3 -I "$ROOT/tools/gh-limit-check")
check "paced rows are not limit hits" '! echo "$out" | grep -q "hit(s)"'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
