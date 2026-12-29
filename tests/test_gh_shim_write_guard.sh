#!/usr/bin/env bash
# Tests #4080 (RCA 0040): tools/gh-shim/gh and gh_limit.run refuse gh
# write verbs when HOME/STATE_DIR is a temp dir. Fake gh, no network.
# GH_GUARD_FAKE_IS_REAL=1 makes the fake count as the real gh.
# Usage: bash tests/test_gh_shim_write_guard.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
SHIM=$ROOT/tools/gh-shim
export GH_LIMIT_DIR=$T/state
unset GH GH_REAL GH_SHIM_SKIP GH_SHIM_ACTIVE
mkdir -p "$T/real" "$T/home"
printf '#!/bin/sh\necho "RAN:$*"\n' > "$T/real/gh"
chmod +x "$T/real/gh"
P=$SHIM:$T/real:/usr/bin:/bin
G=$T/state/guard.tsv
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:-}"; fail=$((fail+1)); fi; }
# sh: run the shim as the "real" gh with a temp HOME
sh_() { env PATH="$P" HOME="$T/home" GH_GUARD_FAKE_IS_REAL=1 GH_CALLER=mytest gh "$@" 2>&1; }

out=$(sh_ issue create -t x); rc=$?
check "W1 issue create refused, exit 78, names caller and verb" '[ $rc = 78 ] && ! echo "$out" | grep -q RAN && echo "$out" | grep -q "refused .issue create. from mytest"'
check "W2 one guard.tsv row naming caller and verb" '[ "$(wc -l < "$G")" = 1 ] && grep -q "mytest	issue create	HOME=" "$G"'
out=$(sh_ api -X POST repos/o/r/issues); rc=$?
check "W3 api -X POST refused" '[ $rc = 78 ] && echo "$out" | grep -q "api -X POST"'
out=$(sh_ api repos/o/r/labels -f name=x); rc=$?
check "W4 api with -f field refused" '[ $rc = 78 ]'
out=$(sh_ api graphql -f "query=mutation { x }"); rc=$?
check "W5 graphql mutation refused" '[ $rc = 78 ]'
out=$(sh_ label create foo); rc=$?
check "W6 label create refused" '[ $rc = 78 ]'
out=$(sh_ issue list); rc=$?
check "W7 issue list runs" '[ $rc = 0 ] && [ "$out" = "RAN:issue list" ]'
out=$(sh_ api graphql -f "query={ viewer { login } }"); rc=$?
check "W8 graphql query runs" '[ $rc = 0 ]'
out=$(sh_ api -X GET search/issues -f q=x); rc=$?
check "W9 api -X GET with field runs" '[ $rc = 0 ]'
out=$(sh_ api repos/o/r); rc=$?
check "W10 plain api GET runs" '[ $rc = 0 ]'
out=$(env PATH="$P" HOME="$T/home" GH_CALLER=mytest gh issue create 2>&1); rc=$?
check "W11 a fake gh under a temp dir still runs (tests fake)" '[ $rc = 0 ] && [ "$out" = "RAN:issue create" ]'
# a non-temp HOME (the clone; the fake gh writes nothing)
N=(env -u STATE_DIR -u XDG_STATE_HOME -u TMPDIR HOME="$ROOT")
out=$("${N[@]}" PATH="$P" GH_GUARD_FAKE_IS_REAL=1 gh issue create 2>&1); rc=$?
check "W12 non-temp HOME and state: write runs" '[ $rc = 0 ] && [ "$out" = "RAN:issue create" ]'
out=$("${N[@]}" PATH="$P" STATE_DIR="$T/st" GH_GUARD_FAKE_IS_REAL=1 gh pr merge 3 2>&1); rc=$?
check "W13 STATE_DIR under temp alone refuses" '[ $rc = 78 ] && echo "$out" | grep -q "STATE_DIR="'
out=$(env HOME="$T/home" GH_GUARD_FAKE_IS_REAL=1 python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1]); import gh_limit
r = gh_limit.run([sys.argv[2], "issue", "comment", "5"], caller="pyt")
q = gh_limit.run([sys.argv[2], "issue", "view", "5"], caller="pyt")
print(r.returncode, q.returncode, q.stdout.strip())' "$ROOT/tools" "$T/real/gh" 2>&1)
check "W14 gh_limit.run refuses comment, runs view" 'echo "$out" | grep -q "refused .issue comment. from pyt" && echo "$out" | grep -q "^78 0 RAN:issue view 5"'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
