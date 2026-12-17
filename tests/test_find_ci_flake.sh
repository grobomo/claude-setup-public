#!/usr/bin/env bash
# Tests for tools/find-ci-flake (#1182): fake gh, no network.
# S=path overrides the tool (mutation checks).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$HERE/tools/find-ci-flake}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
has() { grep -qF -- "$2" <<<"$OUT" && ok || bad "$1: no '$2' in: $OUT"; }
hasnt() { grep -qF -- "$2" <<<"$OUT" && bad "$1: unexpected '$2' in: $OUT" || ok; }
export NOW=1797422400 CI_REPO=example/ci GH=$T/gh T
# fake gh. Runs: 1 = PR 10 (sha aaa); other runs come from $T/others.json
cat > "$T/gh" <<'X'
#!/bin/bash
a="$*"
echo "$a" >> "$T/calls"
case $a in
 "pr view 10 "*) echo '{"headRefOid":"aaa"}' ;;
 "api repos/example/ci/actions/runs?head_sha=aaa"*)
   echo '{"workflow_runs":[{"id":1,"conclusion":"failure"}]}' ;;
 "api repos/example/ci/actions/runs?status=failure"*) cat "$T/others.json" ;;
 "api repos/example/ci/actions/runs/"*"/jobs"*)
   id=${a#*runs/}; id=${id%%/*}
   echo "{\"jobs\":[{\"name\":\"unit\",\"conclusion\":\"failure\"}]}" ;;
 "run view "*)
   id=$3
   [ -f "$T/log$id" ] && cat "$T/log$id" || printf 'unit\tstep\t2026-12-16T10:00:00Z ok\n' ;;
 *) echo "unexpected: $a" >&2; exit 1 ;;
esac
X
chmod +x "$T/gh"
log() { printf 'unit\tTest\t2026-12-16T10:00:00Z %s\n' "$2" > "$T/log$1"; }
log 1 "Error: timeout in test_x"
# 2 matches (PR 20), 3 other error, 4 older than 24h, 5 same PR 10
others() { echo "{\"workflow_runs\":[$1]}" > "$T/others.json"; }
run() { echo "{\"id\":$1,\"created_at\":\"$2\",\"html_url\":\"https://x/runs/$1\",\"pull_requests\":[{\"number\":$3}]}"; }
RECENT=2026-12-16T12:00:00Z   # NOW is 2026-12-16T20:00:00Z
OLD=2026-12-14T12:00:00Z

# match
log 2 "Error: timeout in test_x"
others "$(run 2 $RECENT 20)"
OUT=$("$S" 10 unit 2>&1); has match "first error: Error: timeout in test_x"
has match2 "likely flake: PR 20, run https://x/runs/2"
# no match (different first error)
log 3 "Error: other"
others "$(run 3 $RECENT 21)"
OUT=$("$S" 10 unit 2>&1); has nomatch "first error: Error: timeout"; hasnt nomatch2 "likely flake"
# older than 24 h
others "$(run 2 $OLD 20)"
OUT=$("$S" 10 unit 2>&1); hasnt old "likely flake"
# same PR excluded
log 5 "Error: timeout in test_x"
others "$(run 5 $RECENT 10)"
OUT=$("$S" 10 unit 2>&1); hasnt samepr "likely flake"
# no failed job of that name
OUT=$("$S" 10 nojob 2>&1); rc=$?; [ $rc = 1 ] && ok || bad "nojob rc $rc"
# usage
OUT=$("$S" 2>&1); rc=$?; [ $rc = 2 ] && ok || bad "usage rc $rc"
OUT=$("$S" --help 2>&1); has help "Read-only"
# read-only: only view/api calls
grep -qE '^(run (rerun|cancel)|api .*(-X|--method))' "$T/calls" && bad "write call" || ok
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
